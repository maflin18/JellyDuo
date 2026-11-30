# JellyDuo — Custom Jellyfin Client for iPhone Duo

A native SwiftUI Jellyfin viewer modeled after Stremio's poster-first layout and built around Apple's **Liquid Glass** (iOS 26/27) and **iPhone Duo** adaptive developer guidelines.

## Why this is a source project + automated IPA builder
An `.ipa` is a compiled ARM64 iOS binary linked against Apple's proprietary iOS SDK, which can only be compiled on macOS with Xcode. This package gives you the complete SwiftUI project **plus** a GitHub Actions workflow that compiles an unsigned `JellyDuo.ipa` in the cloud so you can sideload it with **AltStore** even without a Mac.

## Option A: Build `JellyDuo.ipa` via GitHub Actions (No Mac Required)
1. Create a new **private** repository on GitHub.
2. Unzip `JellyDuo.zip` and push all files (including `.github/workflows/build-ipa.yml`) to the repository.
3. Open the **Actions** tab on GitHub, select **Build JellyDuo IPA**, and click **Run workflow**.
4. Wait ~3–5 minutes for the macOS runner to finish, then download the **`JellyDuo-IPA`** artifact from the completed run.
5. Unzip the artifact to get `JellyDuo.ipa`, transfer it to your iPhone Duo (AirDrop, iCloud Drive, or Files), and open it in **AltStore** (`My Apps` -> `+`) to sign and sideload it.

> **Note on iPhone Duo SDK**: Apple recommends compiling with **Xcode 27.1+** (iOS 27 SDK) so the app extends edge-to-edge on both the outer and 7.6-inch inner displays. If GitHub's `macos-latest` runner has an older Xcode preinstalled, update `XCODE_VERSION` in `.github/workflows/build-ipa.yml` once Xcode 27.1 is listed on the runner image, or build locally via Option B.

## Option B: Build Locally on a Mac (Xcode 27.1+)
1. Install XcodeGen if you don't have it:
   ```bash
   brew install xcodegen
   ```
2. Generate and open the Xcode project:
   ```bash
   cd JellyDuo
   xcodegen generate
   open JellyDuo.xcodeproj
   ```
3. In Xcode, select your Apple ID under **Signing & Capabilities** (or leave unsigned to export an IPA for AltStore), then run directly on your **iPhone Duo** or preview poses in **Device Hub**.

## Design & Architecture Highlights
- **Stremio-Inspired Layout**: Clean dark poster-first **Board** (hero banner + Continue Watching + Recently Added), **Discover** (filterable catalog grid), **Library** (Favorites & Collections), **Search**, and a **Detail View** with season/episode picker and stream selector.
- **iPhone Duo Adaptive Guidelines**:
  - Uses standard `TabView` with `.tabViewStyle(.sidebarAdaptable)` so iOS automatically adapts navigation to iPhone Duo's **vertical bar** without custom bar overrides.
  - Size-class-driven (`horizontalSizeClass`) layouts instead of fixed screen widths or `UIScreen.main` checks—expanding from a 3-column outer display layout to a 5+ column inner display grid and 2-pane split Detail View.
  - `UIRequiresFullScreen = false` and multi-scene support enabled for Split View multitasking on the 7.6-inch inner display.
  - `.backgroundExtensionEffect()` on hero backdrops so artwork extends and blurs smoothly beneath vertical bars and sidebars.
- **Liquid Glass Best Practices**:
  - Glass effects (`.glassEffect()` / `GlassEffectContainer`) are reserved strictly for the **floating control and navigation layer** (hero action bar, playback triggers, segmented controls)—never stacked glass-on-glass or applied to poster cards.
- **Jellyfin Integration**:
  - Connects to any LAN or remote Jellyfin server (HTTP/HTTPS) using `/Users/AuthenticateByName`.
  - Stores server credentials securely in the iOS Keychain.
  - Native `AVPlayerViewController` playback with Direct Play / HLS fallback, Picture-in-Picture, resume position support, and playback progress reporting back to Jellyfin.
