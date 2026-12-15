import SwiftUI

// MARK: - Screen modes & menu

enum PodScreenMode {
    case menu, likedSongs, coverFlow, nowPlaying, settings
}

enum PodMenuItem: CaseIterable {
    case likedSongs, coverFlow, shuffle, nowPlaying, settings

    var title: String {
        switch self {
        case .likedSongs: return "Liked Songs"
        case .coverFlow:  return "Cover Flow"
        case .shuffle:    return "Shuffle Songs"
        case .nowPlaying: return "Now Playing"
        case .settings:   return "Settings"
        }
    }
}

// MARK: - OLED accent themes

enum PodAccent: Int, CaseIterable {
    case white, green, amber, red

    var name: String {
        switch self {
        case .white: return "Classic White"
        case .green: return "Spotify Green"
        case .amber: return "Retro Amber"
        case .red:   return "U2 Red"
        }
    }

    var color: Color {
        switch self {
        case .white: return .white
        case .green: return .green
        case .amber: return .orange
        case .red:   return .red
        }
    }

    var next: PodAccent {
        PodAccent(rawValue: (rawValue + 1) % PodAccent.allCases.count) ?? .white
    }
}

// MARK: - Content view

struct ContentView: View {
    @EnvironmentObject var spotify: SpotifyManager

    @State private var screenMode: PodScreenMode = .menu
    @State private var selectedIndex = 0

    // These keys must match what HapticClickManager reads from UserDefaults.
    @AppStorage("haptics_enabled") private var hapticsOn = true
    @AppStorage("sound_enabled") private var soundOn = true
    @AppStorage("wheel_sensitivity") private var wheelSensitivity = 1   // 0 Low, 1 Normal, 2 High
    @AppStorage("oled_accent_index") private var accentIndex = 0

    private let menuItems = PodMenuItem.allCases

    private var accent: PodAccent {
        PodAccent(rawValue: accentIndex) ?? .white
    }

    private var currentAccent: Color { accent.color }

    private var wheelStepAngle: Double {
        switch wheelSensitivity {
        case 0:  return 22.0   // Low
        case 2:  return 9.0    // High
        default: return 14.0   // Normal
        }
    }

    private var needsLogin: Bool {
        !spotify.isAuthenticated && screenMode != .settings
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 26) {
                screen
                    .frame(height: 270)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color(white: 0.25), lineWidth: 2)
                    )
                    .padding(.horizontal, 20)
                    .padding(.top, 12)

                ClickWheelView(
                    stepAngle: wheelStepAngle,
                    onScroll: handleScroll,
                    onSelect: handleSelect,
                    onMenu: handleMenu,
                    onPlayPause: { spotify.togglePlayPause() },
                    onNext: { spotify.nextTrack() },
                    onPrevious: { spotify.previousTrack() }
                )
                .frame(height: 290)
                .padding(.horizontal, 34)

                Spacer()
            }
        }
    }

    // MARK: Screen container

    private var screen: some View {
        VStack(spacing: 0) {
            statusBar
            Divider().background(Color(white: 0.25))

            if needsLogin {
                loginPrompt
            } else {
                screenBody
            }
        }
    }

    private var statusBar: some View {
        HStack {
            Text("PocketPod")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(currentAccent)
            Spacer()
            Image(systemName: spotify.isPlaying ? "play.fill" : "pause.fill")
                .font(.system(size: 10))
                .foregroundStyle(currentAccent)
            Image(systemName: "battery.100")
                .font(.system(size: 12))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(white: 0.12))
    }

    private var loginPrompt: some View {
        VStack(spacing: 10) {
            Image(systemName: "music.note.list")
                .font(.system(size: 30))
                .foregroundStyle(.green)
            Text("Connect Spotify to Start")
                .font(.subheadline.bold())
                .foregroundStyle(.white)
            Text("Press Center Button to Sign In")
                .font(.caption)
                .foregroundStyle(.gray)
            Button("Settings & Custom Client ID") {
                screenMode = .settings
            }
            .font(.caption2)
            .foregroundStyle(.green)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }

    // MARK: Screen bodies

    @ViewBuilder
    private var screenBody: some View {
        switch screenMode {
        case .menu:       menuList
        case .likedSongs: likedSongsList
        case .coverFlow:  CoverFlowView(tracks: spotify.tracks, selectedIndex: $selectedIndex)
        case .nowPlaying: nowPlayingView
        case .settings:   settingsView
        }
    }

    private var menuList: some View {
        VStack(spacing: 0) {
            ForEach(Array(menuItems.enumerated()), id: \.offset) { idx, item in
                HStack {
                    Text(item.title)
                        .font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(idx == selectedIndex ? .black : .white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(idx == selectedIndex ? currentAccent : Color.black)
            }
            Spacer()
        }
        .background(Color.black)
    }

    private var likedSongsList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(spotify.tracks.enumerated()), id: \.element.id) { idx, track in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .lineLimit(1)
                                Text(track.artist)
                                    .font(.system(size: 11))
                                    .opacity(0.75)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                        .id(idx)
                        .foregroundStyle(idx == selectedIndex ? .black : .white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(idx == selectedIndex ? currentAccent : Color.black)
                    }
                }
            }
            .onChange(of: selectedIndex) { _, newValue in
                withAnimation(.easeOut(duration: 0.1)) {
                    proxy.scrollTo(newValue, anchor: .center)
                }
            }
        }
        .background(Color.black)
    }

    private var nowPlayingView: some View {
        HStack(spacing: 14) {
            AsyncImage(url: spotify.currentTrack?.albumArtURL) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                RoundedRectangle(cornerRadius: 6).fill(Color(white: 0.15))
            }
            .frame(width: 115, height: 115)
            .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 6) {
                Text(spotify.currentTrack?.title ?? "Not Playing")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Text(spotify.currentTrack?.artist ?? "")
                    .font(.system(size: 13))
                    .foregroundStyle(.gray)
                    .lineLimit(1)
                Text(spotify.currentTrack?.albumName ?? "")
                    .font(.system(size: 11))
                    .foregroundStyle(currentAccent.opacity(0.85))
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }

    private var settingsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Taptic Engine Clicks", isOn: $hapticsOn)
                    .font(.system(size: 13, weight: .semibold))
                    .tint(currentAccent)

                Toggle("Wheel Click Sound", isOn: $soundOn)
                    .font(.system(size: 13, weight: .semibold))
                    .tint(currentAccent)

                HStack {
                    Text("Wheel Sensitivity")
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Picker("", selection: $wheelSensitivity) {
                        Text("Low").tag(0)
                        Text("Normal").tag(1)
                        Text("High").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 155)
                }

                HStack {
                    Text("OLED Theme")
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Button(accent.name) {
                        accentIndex = accent.next.rawValue
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(currentAccent)
                }

                Divider().background(Color(white: 0.25))

                Text("Custom Spotify Client ID (Optional)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.gray)

                TextField("Leave blank to use built-in ID", text: $spotify.customClientID)
                    .font(.system(size: 11, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(6)
                    .background(Color(white: 0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                if spotify.isAuthenticated {
                    HStack {
                        Button("Refresh Library") {
                            Task { await spotify.fetchLikedSongs() }
                        }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.green)

                        Spacer()

                        Button("Sign Out") {
                            spotify.logout()
                            screenMode = .menu
                        }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.red)
                    }
                    .padding(.top, 4)
                }
            }
            .padding(12)
        }
        .foregroundStyle(.white)
        .background(Color.black)
    }

    // MARK: Click wheel handlers

    private func handleScroll(_ delta: Int) {
        let count: Int
        switch screenMode {
        case .menu:                   count = menuItems.count
        case .likedSongs, .coverFlow: count = spotify.tracks.count
        case .nowPlaying, .settings:  return
        }
        guard count > 0 else { return }
        selectedIndex = min(max(selectedIndex + delta, 0), count - 1)
    }

    private func handleSelect() {
        if needsLogin {
            spotify.login()
            return
        }

        switch screenMode {
        case .menu:
            guard menuItems.indices.contains(selectedIndex) else { return }
            switch menuItems[selectedIndex] {
            case .likedSongs:
                selectedIndex = 0
                screenMode = .likedSongs
            case .coverFlow:
                selectedIndex = 0
                screenMode = .coverFlow
            case .shuffle:
                if let random = spotify.tracks.randomElement() {
                    spotify.play(track: random)
                    screenMode = .nowPlaying
                }
            case .nowPlaying:
                screenMode = .nowPlaying
            case .settings:
                screenMode = .settings
            }

        case .likedSongs, .coverFlow:
            if spotify.tracks.indices.contains(selectedIndex) {
                spotify.play(track: spotify.tracks[selectedIndex])
                screenMode = .nowPlaying
            }

        case .nowPlaying:
            spotify.togglePlayPause()

        case .settings:
            handleMenu()
        }
    }

    private func handleMenu() {
        guard screenMode != .menu else { return }
        selectedIndex = 0
        screenMode = .menu
    }
}
