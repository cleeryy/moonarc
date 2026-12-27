# MoonArc

<p align="center">
  <img src="docs/screenshots/app-icon.png" width="120" alt="MoonArc icon">
</p>

MoonArc is a native iOS/iPadOS client for [Moonlight](https://moonlight-stream.org) / [Sunshine](https://github.com/SunshineStream/Sunshine) and [Apollo](https://github.com/ClassicOldSong/Apollo) game streaming, built with UIKit in Objective-C. It is a fork of [moonlight-ios](https://github.com/moonlight-stream/moonlight-ios) with a **Coquette pastel theme by default** (and a Monochrome switch), native tab/sidebar navigation, and a large set of features inspired by the Moonlight, Artemis and Apollo ecosystems.

> MoonArc is an independent community fork. It is not affiliated with or endorsed by Moonlight Stream, LizardByte/Sunshine or the Apollo/Artemis projects.

## Screenshots

| Hosts (Coquette) | Host apps | Theme choice |
|---|---|---|
| ![Hosts](docs/screenshots/coquette-hosts.png) | ![Host apps](docs/screenshots/coquette-host-apps.png) | ![Theme](docs/screenshots/coquette-theme-choice.png) |
| **Settings** | **Onboarding** | **Quick menu** |
| ![Settings](docs/screenshots/coquette-settings.png) | ![Onboarding](docs/screenshots/coquette-onboarding.png) | ![Quick menu](docs/screenshots/quick-menu.png) |
| **Performance logs** | **Pairing QR** | **Server Commands** |
| ![Perf logs](docs/screenshots/perf-logs.png) | ![Pairing QR](docs/screenshots/pairing-qr.png) | ![Server Commands](docs/screenshots/server-commands.png) |
| **Fully external display** | **Remote Input** | **iPad sidebar** |
| ![External display](docs/screenshots/external-display.png) | ![Remote Input](docs/screenshots/remote-input.png) | ![iPad](docs/screenshots/ipad-sidebar.png) |
| **OSC editor** | **Settings profiles** | **Monochrome hosts** |
| ![OSC editor](docs/screenshots/osc-editor.png) | ![Profiles](docs/screenshots/settings-profiles.png) | ![Monochrome hosts](docs/screenshots/hosts.png) |

## Features

### Coquette theme & Monochrome switch
- **Coquette** is the default theme: rose poudré, blush, lavender, cream and raspberry accents, SF Rounded typography, larger rounded corners, pastel switches, hearts and sparkles, subtle decorative cards and soft gradients.
- **Monochrome** remains available from **Settings → App Theme** with a live switch, persistence and iCloud sync.
- Full light, dark and high-contrast palettes with WCAG AA contrasts, Dynamic Type, VoiceOver, Reduce Motion, and consistent styling across every screen (hosts, grid, settings, onboarding, devices, stream overlays, keyboard, charts, editors).

### Native iOS/iPadOS navigation and UI
- Native `UITabBarController` with **Home**, **Favorites** and **Settings** tabs; on iPadOS 18+ the native sidebar/tab mode is used.
- Host library with search/filter, pinned/hidden devices, default host, enriched cards, latency, last access, Wake-on-LAN and DLNA/Handoff/Spotlight actions.
- Host app grid pushed with native back swipe; immersive full-screen streaming; Favorites/Recents tab across hosts.
- Full localization (English/French, live switch), accessibility, gamepad navigation, onboarding and settings search.

### Streaming and performance
- H.264, HEVC Main/Main10, AV1 (hardware dependent), HDR metadata, 4K, custom resolutions, 30/60/90/100/120 FPS and 59.94 Hz fractional refresh.
- **Fully external display mode**: mirrored real video on a connected TV/external screen via a dedicated external `AVSampleBufferDisplayLayer`, while controls, quick menu, HUD and gestures stay on the iPhone; automatic resolution and refresh based on the external display geometry, reconnect/disconnect fallbacks, and PiP arbitration.
- **Quick menu** and draggable floating button with PiP, stats, keyboard, pause and disconnect shortcuts.
- Livestream health monitoring (RTT, loss, FEC, pending frames, measured bitrate) with **Weak connection · Try X Mbps** advice; adaptive bitrate steps down on reconnect without modifying the saved setting.
- Stream pan/zoom (1–3×), Picture in Picture, zoom badge, stats HUD, connection diagnostics, auto-reconnect and post-stream latency toast.

### Apollo integrations (graceful fallback on Sunshine)
- **Virtual Display** (`VirtualDisplayCapable` / `VirtualDisplayDriverReady`, `virtualDisplay=1`, resolution scale `scaleFactor` 100–200%).
- **Clipboard Sync**: Send / Fetch clipboard from the pause menu (`/actions/clipboard`), status mapping and no content logging.
- **Permissions**: parses the Apollo permission bitmask, shows it in certificate details and blocks/gives explicit errors for denied launches.
- **appuuid** launches, host-provided ordering, zero-width title cleanup, explicit 400/403/404/503 errors.
- **Remote Input / Input Only**: detects Apollo's Remote Input and Terminate UUIDs, badges them in the host grid, launches input-only sessions with `/launch`, HUD/controls without video, PiP/external display disabled.
- **Server Commands**: lists `<ServerCommand>` entries exposed by Apollo (permission-gated, fail-closed), shows a dedicated pause-menu sheet and requires a strong destructive confirmation before sending command id over control packet `0x3000` (`LiSendExecServerCmd`).
- **OTP / QR pairing**: `art://` deep links (canonical `art://host:port?pin=…&passphrase=…&name=…`), strict validation, mandatory confirmation (never auto-adds hosts), 3-minute OTP countdown, AVFoundation QR scanner with paste/photo/manual fallbacks, Apollo `otpauth` hash in pairing, and localized errors.

### Input, haptics and customization
- GameController support (Xbox, DualSense/DualShock, Switch, MFi), rumble, trigger motors, LEDs, gyro, battery, touchpad.
- Rumble fallback to iPhone CoreHaptics, OSC/keyboard haptic feedback, adjustable strength, disable rumble.
- Stick deadzone/anti-deadzone, iPhone gyro fallback, touch sensitivity, auto-center, multi-finger gestures.
- Customizable OSC layout editor with scoped overrides and import/export.
- Editable keyboard shortcuts/macros with a compact accessory toolbar and dictation/text commit hints.
- Absolute remote mouse + local cursor, controller right-stick mouse, and controller diagnostics page.

### Productivity, sync and extras
- Named **settings profiles** and **per-host/app stream presets** (app > host > none).
- Per-session **performance logs** (JSONL, retention, charts detail, CSV/JSON share, delete/clear).
- **Deep links** (`moonarc://` and `art://`), Home Screen quick actions, Siri/Shortcuts activities, Handoff and CoreSpotlight indexing.
- iCloud key-value snapshot sync (hosts, preferences, favorites, default host, settings) with last-write-wins merge and local fallback; no secrets or certificates uploaded.
- Network Advisor (Wi-Fi, wired, cellular, NetBird/VPN, Low Data Mode, Low Power Mode, recommended bitrate), cellular warning and sync controls.
- Pairing PIN sheet, certificate details with SHA-256 fingerprint, rename, revoke pairing, devices page, onboarding and settings reset.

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
   The `moonlight-common-c` submodule points to the MoonArc fork that adds Apollo Server Commands (`LiSendExecServerCmd`).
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

The repository ships an extensive in-app harness suite (`SHADOW_SELFTEST=<mode>`) covering navigation, settings, streaming simulation, Apollo integrations, pairing, external display, server commands, haptics, keyboard accessory bar, adaptive bitrate, accessibility, themes, light/dark and more (65 canonical snapshots).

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
- [Sunshine](https://github.com/SunshineStream/Sunshine) and [Apollo](https://github.com/ClassicOldSong/Apollo) — open-source game stream hosts; Apollo's Virtual Display, Clipboard, Permissions, Remote Input, Server Commands and appuuid extensions are integrated client-side.
- [Artemis](https://github.com/ClassicOldSong/moonlight-android) — feature inspiration for haptics, clipboard, pairing, settings profiles and input options.

Third-party component notices are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
