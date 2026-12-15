import Foundation
import AuthenticationServices
import CryptoKit
import WidgetKit
import UIKit

// MARK: - Model

struct TrackItem: Identifiable, Hashable {
    let id: String
    let title: String
    let artist: String
    let albumName: String
    let albumArtURL: URL?
    let uri: String
}

// MARK: - Manager

@MainActor
final class SpotifyManager: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {

    // MARK: Published state

    @Published var isAuthenticated = false
    @Published var tracks: [TrackItem] = []
    @Published var currentTrack: TrackItem?
    @Published var isPlaying = false
    @Published var statusMessage = ""
    @Published var customClientID: String {
        didSet { UserDefaults.standard.set(customClientID, forKey: Keys.customClientID) }
    }

    // MARK: Private state

    private enum Keys {
        static let customClientID = "custom_spotify_client_id"
        static let accessToken = "spotify_access_token"
        static let refreshToken = "spotify_refresh_token"
    }

    private enum Host {
        static let accounts = "accounts.spotify.com"
        static let api = "api.spotify.com"
    }

    private var accessToken: String? {
        didSet { UserDefaults.standard.set(accessToken, forKey: Keys.accessToken) }
    }
    private var refreshToken: String? {
        didSet { UserDefaults.standard.set(refreshToken, forKey: Keys.refreshToken) }
    }
    private var codeVerifier = ""
    private var authSession: ASWebAuthenticationSession?
    private let sharedDefaults = UserDefaults(suiteName: "group.co.pocketpod.shared")

    var activeClientID: String {
        let trimmed = customClientID.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? Secrets.spotifyClientID : trimmed
    }

    // MARK: Init

    override init() {
        self.customClientID = UserDefaults.standard.string(forKey: Keys.customClientID) ?? ""
        self.accessToken = UserDefaults.standard.string(forKey: Keys.accessToken)
        self.refreshToken = UserDefaults.standard.string(forKey: Keys.refreshToken)
        super.init()

        if accessToken != nil || refreshToken != nil {
            isAuthenticated = true
            Task { await restoreSessionAndFetch() }
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }

    // MARK: Session

    func restoreSessionAndFetch() async {
        _ = await refreshAccessToken()
        if accessToken != nil {
            await fetchLikedSongs()
        }
    }

    func logout() {
        accessToken = nil
        refreshToken = nil
        tracks = []
        currentTrack = nil
        isPlaying = false
        isAuthenticated = false
    }

    func login() {
        codeVerifier = generateCodeVerifier()
        let challenge = generateCodeChallenge(from: codeVerifier)
        let scopes = [
            "user-library-read",
            "user-read-playback-state",
            "user-modify-playback-state",
            "user-read-currently-playing"
        ].joined(separator: " ")

        guard let authURL = makeURL(host: Host.accounts, path: "/authorize", query: [
            URLQueryItem(name: "client_id", value: activeClientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: Secrets.spotifyRedirectURI),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "scope", value: scopes)
        ]) else { return }

        let session = ASWebAuthenticationSession(url: authURL, callbackURLScheme: "comspotify") { [weak self] callbackURL, error in
            Task { @MainActor in
                guard let self else { return }
                self.authSession = nil
                if let callbackURL, error == nil {
                    self.handleRedirectURL(callbackURL)
                } else if let error, (error as? ASWebAuthenticationSessionError)?.code != .canceledLogin {
                    self.statusMessage = "Login failed"
                }
            }
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false
        authSession = session   // keep a strong reference so it isn't deallocated mid-login
        session.start()
    }

    func handleRedirectURL(_ url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let code = components.queryItems?.first(where: { $0.name == "code" })?.value else { return }
        Task { await exchangeCodeForToken(code: code) }
    }

    // MARK: Tokens

    private func exchangeCodeForToken(code: String) async {
        let json = await requestToken([
            URLQueryItem(name: "client_id", value: activeClientID),
            URLQueryItem(name: "grant_type", value: "authorization_code"),
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "redirect_uri", value: Secrets.spotifyRedirectURI),
            URLQueryItem(name: "code_verifier", value: codeVerifier)
        ])

        guard let json, applyTokens(json) else {
            statusMessage = "Login failed"
            return
        }
        isAuthenticated = true
        statusMessage = ""
        await fetchLikedSongs()
    }

    @discardableResult
    func refreshAccessToken() async -> Bool {
        guard let refreshToken else { return false }
        let json = await requestToken([
            URLQueryItem(name: "client_id", value: activeClientID),
            URLQueryItem(name: "grant_type", value: "refresh_token"),
            URLQueryItem(name: "refresh_token", value: refreshToken)
        ])
        guard let json else { return false }
        return applyTokens(json)
    }

    private func requestToken(_ items: [URLQueryItem]) async -> [String: Any]? {
        guard let url = makeURL(host: Host.accounts, path: "/api/token") else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var body = URLComponents()
        body.queryItems = items
        request.httpBody = body.percentEncodedQuery?.data(using: .utf8)

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private func applyTokens(_ json: [String: Any]) -> Bool {
        guard let token = json["access_token"] as? String else { return false }
        accessToken = token
        if let newRefresh = json["refresh_token"] as? String {
            refreshToken = newRefresh
        }
        return true
    }

    // MARK: Library

    func fetchLikedSongs(retryOnUnauthorized: Bool = true) async {
        guard let request = apiRequest(path: "/v1/me/tracks", query: [URLQueryItem(name: "limit", value: "50")]) else { return }

        guard let (data, response) = try? await URLSession.shared.data(for: request) else { return }

        if (response as? HTTPURLResponse)?.statusCode == 401 {
            if retryOnUnauthorized, await refreshAccessToken() {
                await fetchLikedSongs(retryOnUnauthorized: false)
            }
            return
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = json["items"] as? [[String: Any]] else { return }

        tracks = items.compactMap(Self.parseTrack)
        if currentTrack == nil { currentTrack = tracks.first }
    }

    private static func parseTrack(_ entry: [String: Any]) -> TrackItem? {
        guard let track = entry["track"] as? [String: Any],
              let id = track["id"] as? String,
              let name = track["name"] as? String,
              let uri = track["uri"] as? String,
              let artists = track["artists"] as? [[String: Any]],
              let album = track["album"] as? [String: Any],
              let images = album["images"] as? [[String: Any]] else { return nil }

        return TrackItem(
            id: id,
            title: name,
            artist: artists.first?["name"] as? String ?? "Unknown Artist",
            albumName: album["name"] as? String ?? "Unknown Album",
            albumArtURL: (images.first?["url"] as? String).flatMap(URL.init),
            uri: uri
        )
    }

    // MARK: Playback

    func play(track: TrackItem) {
        currentTrack = track
        isPlaying = true
        saveWidgetState(title: track.title, artist: track.artist, isPlaying: true)
        Task { await playOnActiveDevice(uri: track.uri) }
    }

    private func playOnActiveDevice(uri: String) async {
        // Pick the active device, else a phone, else the first available one.
        var targetDeviceID: String?
        if let devReq = apiRequest(path: "/v1/me/player/devices"),
           let (data, _) = try? await URLSession.shared.data(for: devReq),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let devices = json["devices"] as? [[String: Any]] {
            let active = devices.first { ($0["is_active"] as? Bool) == true }
            let phone = devices.first { ($0["type"] as? String)?.lowercased() == "smartphone" }
            targetDeviceID = (active ?? phone ?? devices.first)?["id"] as? String
        }

        var query: [URLQueryItem] = []
        if let targetDeviceID {
            query.append(URLQueryItem(name: "device_id", value: targetDeviceID))
        }

        if let playReq = apiRequest(path: "/v1/me/player/play", method: "PUT", query: query, body: ["uris": [uri]]),
           let (_, response) = try? await URLSession.shared.data(for: playReq),
           let http = response as? HTTPURLResponse,
           http.statusCode == 200 || http.statusCode == 204 {
            statusMessage = ""
            return
        }

        // Fallback: Spotify is suspended in the background, or the account can't use the
        // Web API player. Open the track directly in the Spotify app instead.
        if let deepLink = URL(string: uri) {
            await UIApplication.shared.open(deepLink)
        }
    }

    func togglePlayPause() {
        isPlaying.toggle()
        if let currentTrack {
            saveWidgetState(title: currentTrack.title, artist: currentTrack.artist, isPlaying: isPlaying)
        }
        sendPlaybackCommand(endpoint: isPlaying ? "play" : "pause", method: "PUT")
    }

    func nextTrack() {
        if let current = currentTrack,
           let idx = tracks.firstIndex(of: current),
           tracks.indices.contains(idx + 1) {
            play(track: tracks[idx + 1])
        } else {
            sendPlaybackCommand(endpoint: "next", method: "POST")
        }
    }

    func previousTrack() {
        if let current = currentTrack,
           let idx = tracks.firstIndex(of: current),
           tracks.indices.contains(idx - 1) {
            play(track: tracks[idx - 1])
        } else {
            sendPlaybackCommand(endpoint: "previous", method: "POST")
        }
    }

    private func sendPlaybackCommand(endpoint: String, method: String, body: [String: Any]? = nil) {
        guard let request = apiRequest(path: "/v1/me/player/\(endpoint)", method: method, body: body) else { return }
        URLSession.shared.dataTask(with: request).resume()
    }

    // MARK: Widget

    private func saveWidgetState(title: String, artist: String, isPlaying: Bool) {
        sharedDefaults?.set(title, forKey: "widget_track_title")
        sharedDefaults?.set(artist, forKey: "widget_track_artist")
        sharedDefaults?.set(isPlaying, forKey: "widget_is_playing")
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Request helpers

    private func makeURL(host: String, path: String, query: [URLQueryItem] = []) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        if !query.isEmpty { components.queryItems = query }
        return components.url
    }

    /// Builds an authorized request against the Spotify Web API.
    private func apiRequest(path: String,
                            method: String = "GET",
                            query: [URLQueryItem] = [],
                            body: [String: Any]? = nil) -> URLRequest? {
        guard let token = accessToken,
              let url = makeURL(host: Host.api, path: path, query: query) else { return nil }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        return request
    }

    // MARK: PKCE

    private func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URL(Data(bytes))
    }

    private func generateCodeChallenge(from verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    private func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
