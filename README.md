![PocketPod](pocketpod.png)

# About

**PocketPod** brings back the classic iPod experience to modern iOS devices—built natively in **Swift & SwiftUI** with Taptic Engine click-wheel feedback, 120Hz 3D Cover Flow, pure-black OLED themes, Home Screen widgets, and Spotify integration.

# NEEDED

**SPOTIFY PREMIUM** is needed to be able to use the spotify features

## Roadmap

- [X] Native iOS (OLED & 120Hz ProMotion support)
- [X] Taptic Engine Click Wheel & Click Audio
- [X] 3D Cover Flow
- [X] Home Screen Widget (WidgetKit)
- [X] Spotify Login, Liked Songs & Shuffle
- [ ] Apple Music *(In progress — no planned release date)*
- [ ] Local .mp3 playing *(In progress - no planned release date)*

# Installation

Make the ipa and follow the **[Sideloading Guide](Sideloading.md)** for **SideStore**, **AltStore**, or **ESign**.

# Contribute & Build from Source

## Stack

* **App & UI:** Swift / SwiftUI (iOS 17+)
* **Widgets:** WidgetKit
* **Build System:** XcodeGen (`project.yml`) + GitHub Actions
* **API:** Spotify Web API (OAuth 2.0 PKCE)

## Cloud Build via GitHub Actions *(No Mac Required)*

1. Fork this repository.
2. Go to **Settings → Secrets and variables → Actions** and add:
   * `SPOTIFY_CLIENT_ID` — Your Spotify Client ID
   * `SPOTIFY_REDIRECT_URI` — `comspotify://co.pocketpod`
3. In your [Spotify Developer Dashboard](https://spotify.com), add `comspotify://co.pocketpod` under **Redirect URIs** and `co.pocketpod.app` under **iOS App Bundles**.
4. Open the **Actions** tab, select **Build PocketPod (Native SwiftUI)**, and click **Run workflow**.
5. Download `PocketPod-iOS-IPA` from the completed run's **Artifacts**.
