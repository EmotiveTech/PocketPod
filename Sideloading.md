# Sideloading PocketPod on iOS

## Before You Start
1. **Download the IPA:** Grab `PocketPod-unsigned.ipa` from the **[Releases](../../releases)** tab or extract it from the `PocketPod-iOS-IPA` artifact in **[Actions](../../actions)**.
2. **Bundle ID Matching:** Ensure your sideloading tool signs the app with `co.pocketpod.app` (matching your Spotify Developer Dashboard **iOS App Bundles** entry).

## Method 1: SideStore *(Recommended)*
1. Ensure **SideStore** is installed and your loopback VPN is active.
2. Open **SideStore → My Apps → `+`** and select `PocketPod-unsigned.ipa`.
3. Sign, install, and refresh once every **7 days**.

## Method 2: AltStore
1. Ensure **AltServer** is running on your computer and connected to your iPhone.
2. Open **AltStore → My Apps → `+`** and select `PocketPod-unsigned.ipa`.
3. Refresh once every **7 days**.

## Method 3: ESign
1. Open **ESign**, import `PocketPod-unsigned.ipa`, and tap **Signature**.
2. Verify the Bundle ID is set to `co.pocketpod.app`, tap **Signature**, and tap **Install**.
