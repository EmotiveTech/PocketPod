import Foundation
import AuthenticationServices
import CryptoKit
import WidgetKit
import UIKit
@preconcurrency import SpotifyiOS

struct TrackItem: Identifiable, Hashable {
    let id: String
    let title: String
    let artist: String
    let albumName: String
    let albumArtURL: URL?
    let uri: String
}

@MainActor
final class SpotifyManager: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding, SPTAppRemoteDelegate, SPTAppRemotePlayerStateDelegate {
    @Published var isAuthenticated = false
    @Published var tracks: [TrackItem] = []
    @Published var currentTrack: TrackItem?
    @Published var isPlaying = false
    @Published var statusMessage = ""
    @Published var customClientID: String {
        didSet { UserDefaults.standard.set(customClientID, forKey: "custom_spotify_client_id") }
    }

    // Web API token (library) and App Remote token (playback) are kept apart,
    // because the token Spotify returns for playback cannot read your library.
    private var accessToken: String? {
        didSet { UserDefaults.standard.set(accessToken, forKey: "spotify_access_token") }
    }
    private var refreshToken: String? {
        didSet { UserDefaults.standard.set(refreshToken, forKey: "spotify_refresh_token") }
    }
    private var remoteToken: String? {
        didSet { UserDefaults.standard.set(remoteToken, forKey: "spotify_remote_token") }
    }
    private var codeVerifier = ""
    private var pendingTrackURI: String?
    private var wakeSpotifyIfConnectFails = false
    private let sharedDefaults = UserDefaults(suiteName: "group.co.pocketpod.shared")

    var activeClientID: String {
        let trimmed = customClientID.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? Secrets.spotifyClientID : trimmed
    }

    private lazy var appRemote: SPTAppRemote = {
        let redirect = URL(string: Secrets.spotifyRedirectURI) ?? URL(string: "comspotify://co.pocketpod")!
        let config = SPTConfiguration(clientID: activeClientID, redirectURL: redirect)
        let remote = SPTAppRemote(configuration: config, logLevel: .error)
        remote.delegate = self
        return remote
    }()

    override init() {
        let defaults = UserDefaults.standard
        customClientID = defaults.string(forKey: "custom_spotify_client_id") ?? ""
        accessToken = defaults.string(forKey: "spotify_access_token")
        refreshToken = defaults.string(forKey: "spotify_refresh_token")
        remoteToken = defaults.string(forKey: "spotify_remote_token")
        super.init()

        NotificationCenter.default.addObserver(self, selector: #selector(appBecameActive),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appWillResignActive),
                                               name: UIApplication.willResignActiveNotification, object: nil)

        if accessToken != nil || refreshToken != nil {
            isAuthenticated = true
            Task { await restoreSessionAndFetch() }
        }
    }

    // MARK: - App lifecycle

    @objc private func appBecameActive() {
        if isAuthenticated { connectRemote() }
    }

    @objc private func appWillResignActive() {
        if appRemote.isConnected { appRemote.disconnect() }
    }

    private func connectRemote() {
        guard !appRemote.isConnected, let token = remoteToken ?? accessToken else { return }
        appRemote.connectionParameters.accessToken = token
        appRemote.connect()
    }

    // MARK: - Login

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }

    func login() {
        codeVerifier = generateCodeVerifier()
        let scopes = [
            "app-remote-control",
            "user-library-read",
            "user-read-playback-state",
            "user-modify-playback-state",
            "user-read-currently-playing"
        ].joined(separator: " ")

        guard var components = URLComponents(string: spotifyURL("accounts", "/authorize")) else { return }
        components.queryItems = [
            URLQueryItem(name: "client_id", value: activeClientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: Secrets.spotifyRedirectURI),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: generateCodeChallenge(from: codeVerifier)),
            URLQueryItem(name: "scope", value: scopes)
        ]
        guard let authURL = components.url else { return }

        let session = ASWebAuthenticationSession(url: authURL, callbackURLScheme: "comspotify") { [weak self] callbackURL, error in
            guard let callbackURL, error == nil else { return }
            Task { @MainActor in self?.handleRedirectURL(callbackURL) }
        }
        session.presentationContextProvider = self
        session.start()
    }

    func handleRedirectURL(_ url: URL) {
        // Coming back from the Spotify app
        if let params = appRemote.authorizationParameters(from: url) {
            if let token = params[SPTAppRemoteAccessTokenKey] {
                remoteToken = token
                connectRemote()
                return
            }
            if let message = params[SPTAppRemoteErrorDescriptionKey] {
                statusMessage = message
                return
            }
        }

        // Coming back from the web login
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let code = components.queryItems?.first(where: { $0.name == "code" })?.value else { return }
        Task {
            let ok = await requestToken([
                "grant_type": "authorization_code",
                "code": code,
                "redirect_uri": Secrets.spotifyRedirectURI,
                "code_verifier": codeVerifier
            ])
            if ok {
                isAuthenticated = true
                await fetchLikedSongs()
                connectRemote()
            } else {
                statusMessage = "Login failed"
            }
        }
    }

    private func requestToken(_ fields: [String: String]) async -> Bool {
        guard let url = URL(string: spotifyURL("accounts", "/api/token")) else { return false }
        var body = URLComponents()
        body.queryItems = [URLQueryItem(name: "client_id", value: activeClientID)]
            + fields.map { URLQueryItem(name: $0.key, value: $0.value) }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = body.percentEncodedQuery?.data(using: .utf8)

        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = json["access_token"] as? String else { return false }
        accessToken = token
        if let next = json["refresh_token"] as? String { refreshToken = next }
        return true
    }

    @discardableResult
    func refreshAccessToken() async -> Bool {
        guard let refreshToken else { return false }
        return await requestToken(["grant_type": "refresh_token", "refresh_token": refreshToken])
    }

    func restoreSessionAndFetch() async {
        await refreshAccessToken()
        await fetchLikedSongs()
        connectRemote()
    }

    func logout() {
        if appRemote.isConnected { appRemote.disconnect() }
        accessToken = nil
        refreshToken = nil
        remoteToken = nil
        pendingTrackURI = nil
        tracks = []
        currentTrack = nil
        isPlaying = false
        isAuthenticated = false
    }

    // MARK: - Library

    func fetchLikedSongs() async {
        await fetchLikedSongs(retryOnExpiry: true)
    }

    private func fetchLikedSongs(retryOnExpiry: Bool) async {
        guard let token = accessToken,
              let url = URL(string: spotifyURL("api", "/v1/me/tracks?limit=50")) else { return }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let status = (response as? HTTPURLResponse)?.statusCode else {
            statusMessage = "No connection"
            return
        }
        if status == 401, retryOnExpiry, await refreshAccessToken() {
            await fetchLikedSongs(retryOnExpiry: false)
            return
        }
        guard status == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = json["items"] as? [[String: Any]] else {
            statusMessage = "Spotify error \(status)"
            return
        }

        tracks = items.compactMap { entry -> TrackItem? in
            guard let track = entry["track"] as? [String: Any],
                  let id = track["id"] as? String,
                  let name = track["name"] as? String,
                  let uri = track["uri"] as? String else { return nil }
            let artists = track["artists"] as? [[String: Any]]
            let album = track["album"] as? [String: Any]
            let images = album?["images"] as? [[String: Any]]
            let art = images?.first?["url"] as? String
            return TrackItem(
                id: id,
                title: name,
                artist: artists?.first?["name"] as? String ?? "Unknown Artist",
                albumName: album?["name"] as? String ?? "Unknown Album",
                albumArtURL: art.flatMap { URL(string: $0) },
                uri: uri
            )
        }
        if currentTrack == nil { currentTrack = tracks.first }
    }

    // MARK: - Playback

    func play(track: TrackItem) {
        currentTrack = track
        isPlaying = true
        saveWidgetState()

        if appRemote.isConnected {
            appRemote.playerAPI?.play(track.uri, callback: nil)
            return
        }
        // Try a quiet connection first; open Spotify only if that fails.
        pendingTrackURI = track.uri
        wakeSpotifyIfConnectFails = true
        if remoteToken ?? accessToken != nil {
            connectRemote()
        } else {
            wakeSpotify()
        }
    }

    private func wakeSpotify() {
        wakeSpotifyIfConnectFails = false
        appRemote.authorizeAndPlayURI(pendingTrackURI ?? "", completionHandler: { [weak self] installed in
            guard !installed else { return }
            Task { @MainActor in self?.statusMessage = "Install the Spotify app" }
        })
    }

    func togglePlayPause() {
        guard appRemote.isConnected else {
            if let currentTrack { play(track: currentTrack) }
            return
        }
        isPlaying.toggle()
        if isPlaying {
            appRemote.playerAPI?.resume(nil)
        } else {
            appRemote.playerAPI?.pause(nil)
        }
        saveWidgetState()
    }

    func nextTrack() { step(by: 1) }

    func previousTrack() { step(by: -1) }

    private func step(by offset: Int) {
        if let currentTrack, let index = tracks.firstIndex(of: currentTrack),
           tracks.indices.contains(index + offset) {
            play(track: tracks[index + offset])
        } else if offset > 0 {
            appRemote.playerAPI?.skip(toNext: nil)
        } else {
            appRemote.playerAPI?.skip(toPrevious: nil)
        }
    }

    // MARK: - Spotify delegates

    nonisolated func appRemoteDidEstablishConnection(_ appRemote: SPTAppRemote) {
        Task { @MainActor in
            statusMessage = ""
            wakeSpotifyIfConnectFails = false
            self.appRemote.playerAPI?.delegate = self
            self.appRemote.playerAPI?.subscribe(toPlayerState: nil)
            if let uri = pendingTrackURI {
                pendingTrackURI = nil
                self.appRemote.playerAPI?.play(uri, callback: nil)
            }
        }
    }

    nonisolated func appRemote(_ appRemote: SPTAppRemote, didFailConnectionAttemptWithError error: Error?) {
        Task { @MainActor in
            if wakeSpotifyIfConnectFails { wakeSpotify() }
        }
    }

    nonisolated func appRemote(_ appRemote: SPTAppRemote, didDisconnectWithError error: Error?) {}

    nonisolated func playerStateDidChange(_ playerState: SPTAppRemotePlayerState) {
        let paused = playerState.isPaused
        let uri = playerState.track.uri
        Task { @MainActor in
            isPlaying = !paused
            if let match = tracks.first(where: { $0.uri == uri }) { currentTrack = match }
            saveWidgetState()
        }
    }

    // MARK: - Helpers

    private func spotifyURL(_ subdomain: String, _ path: String) -> String {
        "https://" + [subdomain, "spotify", "com"].joined(separator: ".") + path
    }

    private func saveWidgetState() {
        guard let currentTrack else { return }
        sharedDefaults?.set(currentTrack.title, forKey: "widget_track_title")
        sharedDefaults?.set(currentTrack.artist, forKey: "widget_track_artist")
        sharedDefaults?.set(isPlaying, forKey: "widget_is_playing")
        WidgetCenter.shared.reloadAllTimelines()
    }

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
