import Foundation
import AuthenticationServices
import CryptoKit
import WidgetKit

struct TrackItem: Identifiable, Hashable {
    let id: String
    let title: String
    let artist: String
    let albumName: String
    let albumArtURL: URL?
    let uri: String
}

@MainActor
final class SpotifyManager: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    @Published var isAuthenticated = false
    @Published var tracks: [TrackItem] = []
    @Published var currentTrack: TrackItem?
    @Published var isPlaying = false
    @Published var customClientID: String {
        didSet { UserDefaults.standard.set(customClientID, forKey: "custom_spotify_client_id") }
    }

    private var accessToken: String?
    private var codeVerifier: String = ""
    private let sharedDefaults = UserDefaults(suiteName: "group.co.pocketpod.shared")

    var activeClientID: String {
        let trimmed = customClientID.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? Secrets.spotifyClientID : trimmed
    }

    override init() {
        self.customClientID = UserDefaults.standard.string(forKey: "custom_spotify_client_id") ?? ""
        super.init()
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }

    func login() {
        codeVerifier = generateCodeVerifier()
        let challenge = generateCodeChallenge(from: codeVerifier)
        let scopes = [
            "user-library-read",
            "user-read-playback-state",
            "user-modify-playback-state",
            "user-read-currently-playing"
        ].joined(separator: "%20")

        let encodedRedirect = Secrets.spotifyRedirectURI.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let authURLString = "https://spotify.com"

        guard let authURL = URL(string: authURLString) else { return }

        let session = ASWebAuthenticationSession(url: authURL, callbackURLScheme: "comspotify") { [weak self] callbackURL, error in
            guard let self, let callbackURL, error == nil else { return }
            Task { @MainActor in
                self.handleRedirectURL(callbackURL)
            }
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false
        session.start()
    }

    func handleRedirectURL(_ url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let code = components.queryItems?.first(where: { $0.name == "code" })?.value else { return }
        Task { await exchangeCodeForToken(code: code) }
    }

    private func exchangeCodeForToken(code: String) async {
        guard let url = URL(string: "https://spotify.com") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let bodyParams = [
            "client_id": activeClientID,
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": Secrets.spotifyRedirectURI,
            "code_verifier": codeVerifier
        ]
        request.httpBody = bodyParams
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")" }
            .joined(separator: "&")
            .data(using: .utf8)

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let token = json["access_token"] as? String {
                self.accessToken = token
                self.isAuthenticated = true
                await fetchLikedSongs()
            }
        } catch {
            print("Token exchange failed: \(error)")
        }
    }

    func fetchLikedSongs() async {
        guard let token = accessToken,
              let url = URL(string: "https://spotify.com") else { return }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let items = json["items"] as? [[String: Any]] {
                self.tracks = items.compactMap { entry in
                    guard let track = entry["track"] as? [String: Any],
                          let id = track["id"] as? String,
                          let name = track["name"] as? String,
                          let uri = track["uri"] as? String,
                          let artists = track["artists"] as? [[String: Any]],
                          let album = track["album"] as? [String: Any],
                          let images = album["images"] as? [[String: Any]] else { return nil }

                    let artistName = artists.first?["name"] as? String ?? "Unknown Artist"
                    let albumName = album["name"] as? String ?? "Unknown Album"
                    let artString = images.first?["url"] as? String
                    return TrackItem(
                        id: id,
                        title: name,
                        artist: artistName,
                        albumName: albumName,
                        albumArtURL: artString.flatMap(URL.init),
                        uri: uri
                    )
                }
                if currentTrack == nil { currentTrack = tracks.first }
            }
        } catch {
            print("Failed to fetch tracks: \(error)")
        }
    }

    func play(track: TrackItem) {
        currentTrack = track
        isPlaying = true
        saveWidgetState(title: track.title, artist: track.artist, isPlaying: true)
        sendPlaybackCommand(endpoint: "play", method: "PUT", body: ["uris": [track.uri]])
    }

    func togglePlayPause() {
        isPlaying.toggle()
        if let currentTrack {
            saveWidgetState(title: currentTrack.title, artist: currentTrack.artist, isPlaying: isPlaying)
        }
        sendPlaybackCommand(endpoint: isPlaying ? "play" : "pause", method: "PUT")
    }

    func nextTrack() {
        sendPlaybackCommand(endpoint: "next", method: "POST")
    }

    func previousTrack() {
        sendPlaybackCommand(endpoint: "previous", method: "POST")
    }

    private func sendPlaybackCommand(endpoint: String, method: String, body: [String: Any]? = nil) {
        guard let token = accessToken,
              let url = URL(string: "https://spotify.com") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        URLSession.shared.dataTask(with: request).resume()
    }

    private func saveWidgetState(title: String, artist: String, isPlaying: Bool) {
        sharedDefaults?.set(title, forKey: "widget_track_title")
        sharedDefaults?.set(artist, forKey: "widget_track_artist")
        sharedDefaults?.set(isPlaying, forKey: "widget_is_playing")
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func generateCodeChallenge(from verifier: String) -> String {
        let hash = SHA256.hash(data: Data(verifier.utf8))
        return Data(hash).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

