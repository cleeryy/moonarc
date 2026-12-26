# MoonArc

<p align="center">
  <img src="docs/screenshots/app-icon.png" width="120" alt="MoonArc icon">
</p>

MoonArc is a native iOS/iPadOS client for [Moonlight](https://moonlight-stream.org) / [Sunshine](https://github.com/SunshineStream/Sunshine) and [Apollo](https://github.com/ClassicOldSong/Apollo) game streaming, built with UIKit in Objective-C. It is a fork of [moonlight-ios](https://github.com/moonlight-stream/moonlight-ios) with a strict monochrome black-and-white interface, a native tab-based navigation, and a large set of additional features inspired by the Moonlight, Artemis and Apollo ecosystems.

> MoonArc is an independent community fork. It is not affiliated with or endorsed by Moonlight Stream, LizardByte/Sunshine or the Apollo/Artemis projects.

## Screenshots

| Hosts | Host apps | Favorites |
|---|---|---|
| ![Hosts](docs/screenshots/hosts.png) | ![Host apps](docs/screenshots/host-apps.png) | ![Favorites](docs/screenshots/favorites.png) |
| **Virtual Display & settings** | **Clipboard sync** | **Stream health** |
| ![Virtual Display](docs/screenshots/virtual-display.png) | ![Clipboard](docs/screenshots/clipboard-pause-menu.png) | ![Stream health](docs/screenshots/stream-health.png) |
| **Light mode — hosts** | **Light mode — settings** | **Pause menu** |
| ![Light hosts](docs/screenshots/hosts-light.png) | ![Light settings](docs/screenshots/settings-light.png) | ![App icon](docs/screenshots/app-icon.png) |

## Features

### Native iOS navigation and UI
- Monochrome black-and-white design system with light/dark dynamic colors and high-contrast support.
- Native `UITabBarController` with **Home**, **Favorites** and **Settings** tabs, each with its own navigation stack.
- Host library with search/filter, pinned and hidden devices, enriched cards, latency, last access and Wake-on-LAN.
- Host app grid pushed with native back button and swipe-back gesture; stream playback in immersive full-screen.
- Favorites/Recents tab across all hosts with direct launch, open host, and remove actions.
- Full localization: English and French, switchable in-app; accessibility (VoiceOver, Dynamic Type, Reduce Motion), gamepad focus.

### Streaming and performance
- H.264, HEVC Main/Main10, AV1 (hardware dependent), HDR metadata, 4K and custom resolutions, 120 fps.
- Persistent box-art cache with validation and bounded background prefetch, skeleton placeholders and partial cell reload.
- Livestream health monitoring (RTT, loss, FEC, pending frames, measured bitrate) with an on-screen **Weak connection · Try X Mbps** hint.
- Adaptive bitrate on auto-reconnect: steps down through presets after a network failure without changing the saved setting (up to 3 steps, floor 5 Mbps).
- Auto-reconnect, connection diagnostics, full statistics HUD with health and measured bitrate.

### Network awareness
- Detects Wi-Fi, wired, cellular (5G/LTE) and NetBird/VPN, plus Low Data Mode and Low Power Mode.
- Recommends a bitrate per network and applies effective reductions (without modifying saved preferences).
- Cellular data warning, manual **Sync Now** and an option to disable network-aware bitrate.

### Apollo integrations (graceful fallback on Sunshine)
- **Virtual Display** support (`VirtualDisplayCapable` / `VirtualDisplayDriverReady`, `virtualDisplay=1`, `scaleFactor`).
- **Clipboard Sync**: Send / Fetch clipboard from the stream pause menu (`/actions/clipboard`).
- **Permissions**: parses the Apollo permission bitmask, shows it in certificate details and blocks/gives explicit errors for denied launches.
- **appuuid** launches, host-provided app ordering, zero-width title cleanup, explicit 400/403/404/503 messages.
- Remote Input / Input Only and OTP/QR pairing are on the roadmap.

### Security, devices and sync
- Pairing PIN sheet, certificate details with SHA-256 fingerprint, rename, revoke pairing, hide/show and paired devices page.
- iCloud key-value snapshot sync (hosts, preferences, favorites, default host, settings, continuity) with last-write-wins merge and local fallback.
- Handoff activities for host/app continuity; no secrets or certificates are uploaded.

### Input and haptics
- GameController support (Xbox, DualSense/DualShock, Switch, MFi), rumble, trigger motors, LEDs, gyro, battery, touchpad.
- Rumble fallback to iPhone haptics (CoreHaptics), OSC/keyboard haptic feedback, adjustable strength, disable rumble.
- Adjustable radial stick deadzone and anti-deadzone, plus iPhone gyro fallback when a controller has no motion sensors.
- Stylus/Apple Pencil support, mouse/touchpad, on-screen controls, compact scrollable keyboard accessory bar with sticky modifiers.

### Onboarding and extras
- First-launch native onboarding with Sunshine setup guide; replayable from Settings.
- Settings search, reset, streaming profiles, Adaptive Bitrate, Virtual Display, Resolution Scale, Haptic Strength, Network Advisor, Sync.

## Requirements

- macOS with Xcode 26 or newer (iOS/iPadOS 15.0+ deployment target).
- A Sunshine or Apollo host on the network.
- For device builds: an Apple Developer team in Xcode (free provisioning works; change the bundle identifier to something unique to you).

## Building

1. Clone recursively:
   ```bash
   git clone --recursive https://github.com/cleeryy/moonarc.git
   cd moonarc
   ```
   If you already cloned without submodules: `git submodule update --init --recursive`.
2. Download prebuilt dependencies:
   ```bash
   python3 setup-deps.py
   ```
3. Open `Moonlight.xcodeproj` in Xcode, select the **Moonlight** scheme.
   - For a real device: open *Signing & Capabilities*, select your team, and change the bundle identifier.
4. Build and run (Cmd+R).

Command-line simulator build:
```bash
xcodebuild -project Moonlight.xcodeproj -scheme Moonlight -configuration Debug \
  -sdk iphonesimulator -destination "generic/platform=iOS Simulator" \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```

## Self-tests

The repository ships an extensive in-app harness suite (`SHADOW_SELFTEST=<mode>`) covering navigation, settings, streaming simulation, Apollo integrations, haptics, keyboard accessory bar, adaptive bitrate, accessibility, light/dark and more.

Run the full suite from your Mac using `scripts/run_selftests.sh`:
```bash
MAC_HOST=your-mac-ssh-host UDID=<simulator-udid> ./scripts/run_selftests.sh
```
`MAC_HOST` can be `localhost` if you run the script directly on the Mac. Available modes are documented in `scripts/run_selftests.sh`.

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md).

## License and credits

MoonArc is licensed under the **GNU General Public License v3.0** (see [LICENSE.txt](LICENSE.txt)), inheriting the license of Moonlight iOS and `moonlight-common-c`.

- [moonlight-ios](https://github.com/moonlight-stream/moonlight-ios) and [moonlight-common-c](https://github.com/moonlight-stream/moonlight-common-c) — Moonlight Stream (GPL-3.0), the foundation of this client.
- [Sunshine](https://github.com/SunshineStream/Sunshine) and [Apollo](https://github.com/ClassicOldSong/Apollo) — open-source game stream hosts; Apollo's Virtual Display, Clipboard, Permissions and appuuid extensions are integrated client-side.
- [Artemis](https://github.com/ClassicOldSong/moonlight-android) — feature inspiration for haptics, clipboard, settings profiles and input options.

Third-party component notices are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
