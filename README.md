# MoonArc

<p align="center">
  <img src="docs/screenshots/app-icon.png" width="120" alt="MoonArc icon">
</p>

MoonArc is a native Apple client for [Moonlight](https://moonlight-stream.org) / [Sunshine](https://github.com/SunshineStream/Sunshine) and [Apollo](https://github.com/ClassicOldSong/Apollo) game streaming, with three apps sharing one protocol core:

- **MoonArc for iPhone & iPad** (iOS/iPadOS, UIKit / Objective-C)
- **MoonArc TV** (tvOS, UIKit)
- **MoonArc for macOS** (SwiftUI + AppKit, its own `MoonArcMac.xcodeproj`)

MoonArc is a fork of [moonlight-ios](https://github.com/moonlight-stream/moonlight-ios) with a plain Apple HIG interface: system light/dark surfaces, one system blue accent, **SF Rounded typography by default** (Classic and Serif available as alternatives), native SF Symbols, standard controls, and accessibility support (Dynamic Type, VoiceOver, Reduce Motion, Increase Contrast).

> MoonArc is an independent community fork. It is not affiliated with or endorsed by Moonlight Stream, LizardByte/Sunshine or the Apollo/Artemis projects.

## Screenshots

### iPhone & iPad

| My PCs (dark) | My PCs (light) | Settings | Streaming & Display |
|---|---|---|---|
| ![Hosts dark](docs/screenshots/hosts-dark.png) | ![Hosts light](docs/screenshots/hosts-light.png) | ![Settings](docs/screenshots/settings-dark.png) | ![Streaming settings](docs/screenshots/settings-streaming.png) |

| Settings light | Appearance | App grid | Onboarding appearance |
|---|---|---|---|
| ![Settings light](docs/screenshots/settings-light.png) | ![Appearance](docs/screenshots/settings-appearance.png) | ![App grid](docs/screenshots/app-grid.png) | ![Onboarding](docs/screenshots/onboarding-appearance.png) |

| Customize PC | Clean Host Cards | Host custom icon | iPad sidebar |
|---|---|---|---|
| ![Customize PC](docs/screenshots/host-customization.png) | ![Clean cards](docs/screenshots/clean-host-cards.png) | ![Host custom icon](docs/screenshots/host-custom-emoji.png) | ![iPad](docs/screenshots/ipad-sidebar.png) |

| Quick menu | Pause menu | Server Commands | Pairing QR |
|---|---|---|---|
| ![Quick menu](docs/screenshots/quick-menu.png) | ![Pause menu](docs/screenshots/clipboard-pause-menu.png) | ![Server Commands](docs/screenshots/server-commands.png) | ![Pairing QR](docs/screenshots/pairing-qr.png) |

| External display | Remote Input | Smart Clipboard | `.art` export |
|---|---|---|---|
| ![External display](docs/screenshots/external-display.png) | ![Remote Input](docs/screenshots/remote-input.png) | ![Smart Clipboard](docs/screenshots/smart-clipboard.png) | ![Art export](docs/screenshots/art-export.png) |

| Stream health advice | Virtual Display | Filters & profiles | OSC layout editor |
|---|---|---|---|
| ![Stream health](docs/screenshots/stream-health.png) | ![Virtual Display](docs/screenshots/virtual-display.png) | ![Profiles](docs/screenshots/settings-profiles.png) | ![OSC editor](docs/screenshots/osc-editor.png) |

### Apple TV

| Hosts | Apps | Settings | Onboarding |
|---|---|---|---|
| ![TV hosts](docs/tv/tv-hosts.png) | ![TV apps](docs/tv/tv-apps.png) | ![TV settings](docs/tv/tv-settings.png) | ![TV onboarding](docs/tv/tv-onboarding.png) |

| Typography | Streaming settings | Empty state |
|---|---|---|
| ![TV typography](docs/tv/tv-typography.png) | ![TV streaming](docs/tv/tv-streaming.png) | ![TV empty](docs/tv/tv-empty.png) |

### macOS

| PCs (light) | Apps | Settings (dark) | Demo stream |
|---|---|---|---|
| ![Mac hosts](MoonArcMac/docs/screenshots/mac-hosts.png) | ![Mac apps](MoonArcMac/docs/screenshots/mac-apps.png) | ![Mac settings](MoonArcMac/docs/screenshots/mac-settings-dark.png) | ![Mac demo stream](MoonArcMac/docs/screenshots/mac-stream-demo.png) |

| Settings (light) | Dark PCs |
|---|---|
| ![Mac settings light](MoonArcMac/docs/screenshots/mac-settings.png) | ![Mac dark](MoonArcMac/docs/screenshots/mac-dark.png) |

## Features

### iPhone & iPad

#### Appearance and customization
- **Plain Apple design system**: neutral light, dark and high-contrast palettes (WCAG AA), a single system blue accent, SF Symbols, native inset-grouped lists and switches.
- **Typography**: SF Rounded by default everywhere, with Classic (SF Pro) and Serif alternatives in Settings > Appearance, preserving weights, Dynamic Type, maximum sizes and tabular digits.
- **Per-host customization**: rename a PC and give it an emoji (free input or presets) or an SF Symbol; shown on host cards, the app grid header, Favorites and Devices.
- **Clean Host Cards**: keep only icon, name and status on PC cards; details remain in the long-press menu.
- **Settings dashboard**: six categories (Appearance, Streaming & Display, Controls & Controllers, Network & Sync, PC & Devices, About & Advanced) with live summaries, sub-categories and global search across every option.

#### Navigation and library
- Native `UITabBarController` with **Home**, **Favorites** and **Settings**; native sidebar/tab layout on iPadOS.
- Host library with search/filter, pinned and hidden devices, default host, enriched cards, latency, last access, Wake-on-LAN and Handoff/Spotlight actions.
- Host app grid pushed with native back swipe; immersive full-screen streaming; Favorites/Recents tab across hosts.
- Full localization (English/French, live switch), accessibility (VoiceOver, Dynamic Type including accessibility sizes, Reduce Motion, Increase Contrast), gamepad navigation, onboarding and settings search.

#### Streaming, display and performance
- H.264, HEVC Main/Main10, AV1 (hardware dependent), HDR metadata, 4K, custom resolutions, 30/60/90/100/120 FPS, 59.94 Hz fractional and **custom refresh rates from 15 to 500 Hz** (144, 165, 240, 119.88, etc.).
- **Fully external display mode**: real mirrored video on a TV/external screen through a dedicated external `AVSampleBufferDisplayLayer`, while controls, quick menu, HUD and gestures stay on the iPhone; automatic resolution/refresh from the external display, reconnect/disconnect fallbacks and PiP arbitration.
- **Quick menu** and draggable floating button with PiP, stats, keyboard, pause and disconnect shortcuts.
- Stream health monitoring (RTT, loss, FEC, pending frames, measured bitrate) with **Weak connection · Try X Mbps** advice; adaptive bitrate steps down on reconnect without changing the saved setting.
- Stream pan/zoom (1–3×), Picture in Picture, zoom badge, stats HUD, connection diagnostics, auto-reconnect and post-stream latency toast.

#### Apollo integrations (graceful fallback on Sunshine)
- **Virtual Display** (`VirtualDisplayCapable` / `VirtualDisplayDriverReady`, `virtualDisplay=1`, resolution scale `scaleFactor` 100–200%).
- **Clipboard Sync** via `/actions/clipboard`, plus **Smart Clipboard Sync** (automatic host → iPhone refresh on foreground/connect/disconnect, opt-in auto-send iPhone → PC, anti-loop hash, no content logging).
- **Permissions**: parses the Apollo permission bitmask, shows it in certificate details, gates launch/clipboard/server-command actions and reports denied launches explicitly.
- **Remote Input / Input Only** and **Terminate App**: detects Apollo's Remote Input/Terminate UUIDs, badges them in the grid, launches input-only sessions with `/launch` and handles the HTTP 410 termination flow.
- **Server Commands**: lists `<ServerCommand>` entries exposed by Apollo (permission-gated, fail-closed), shows a dedicated pause-menu sheet and requires a strong destructive confirmation before sending the command index over control packet `0x3000` (`LiSendExecServerCmd` in the MoonArc `moonlight-common-c` fork).
- **`.art` and `art://launch`**: imports Apollo/Artemis `.art` files and `art://launch?...` links (resolving hosts by server unique id/name, launching cached or UUID-only apps with conflict confirmation) and exports/shares `.art` entries from the app menu.
- **OTP / QR pairing**: `art://` deep links (`art://host:port?pin=…&passphrase=…&name=…`), strict validation, mandatory confirmation (never auto-adds hosts), 3-minute OTP countdown, AVFoundation QR scanner with paste/photo/manual fallbacks, Apollo `otpauth` hash in pairing and localized errors.
- **appuuid** launches, `<currentgameuuid>` matching, host-provided ordering, zero-width title cleanup, explicit 400/403/404/503/410 errors.

#### Input, haptics and productivity
- GameController support (Xbox, DualSense/DualShock, Switch, MFi), rumble, trigger motors, LEDs, gyro, battery, touchpad.
- Rumble fallback to iPhone CoreHaptics, OSC/keyboard haptic feedback, adjustable strength, disable rumble.
- Stick deadzone/anti-deadzone, iPhone gyro fallback, touch sensitivity, auto-center, multi-finger gestures.
- Customizable OSC layout editor with scoped overrides and import/export.
- Editable keyboard shortcuts/macros with a compact accessory toolbar and dictation/text commit hints.
- Absolute remote mouse with local cursor, controller right-stick mouse, and controller diagnostics page.
- Named **settings profiles** and **per-host/app stream presets** (app > host > none).
- Per-session **performance logs** (JSONL, retention, charts detail, CSV/JSON share, delete/clear).
- **Deep links** (`moonarc://` and `art://`), Home Screen quick actions, Siri/Shortcuts activities, Handoff and CoreSpotlight indexing.
- iCloud key-value snapshot sync (hosts including custom icons, preferences, typography, favorites, default host, settings) with last-write-wins merge and local fallback; no secrets or certificates uploaded.
- Network Advisor (Wi-Fi, wired, cellular, NetBird/VPN, Low Data Mode, Low Power Mode, recommended bitrate), cellular warning and sync controls.
- Pairing PIN sheet, certificate details with SHA-256 fingerprint, rename, revoke pairing, devices page, onboarding and settings reset.

### Apple TV (MoonArc TV)

- Native tvOS app with focus-driven navigation: host cards (custom emoji/SF Symbol icon, status, pinned, Clean Host Cards, long-press actions, Add PC card), app grid (All/Favorites/Recent/Hidden, sort, Playing/Favorite/Input Only badges, Remote Input and Terminate App) and an empty state.
- Settings in categories (Appearance, Streaming, Controls, Network & Sync, About) persisted to Core Data and legacy tvOS defaults: typography (Rounded/Classic/Serif), Clean Host Cards, language, resolution, frame rate, bitrate, codec, HDR, audio channels, adaptive bitrate, custom refresh rate and more.
- Onboarding, Add PC, PIN pairing and host customization (rename, emoji/SF Symbol) adapted to the Siri Remote.
- Streaming reuses the Moonlight core: Menu opens a focusable pause menu (Resume, Disconnect, Stats, Server Commands), double Menu returns, Play/Pause toggles pause; HUD and Remote Input stay available.
- Apollo extras on TV: Server Commands, Remote Input, Terminate App; neutral Apple appearance (system surfaces, blue accent, SF Rounded default) with clear focus states.

### macOS (MoonArcMac)

A standalone SwiftUI + AppKit app in `MoonArcMac.xcodeproj` (bundle `org.moonarc.mac`). See [MoonArcMac/README.md](MoonArcMac/README.md) for details.

- Native sidebar (PCs, Favorites, Recents, Settings), toolbar with search and shortcuts (⌘N, ⌘R, ⌘1–3, ⇧⌘D, ⌘,), host cards with custom icon, status, latency, last game, favorite star, pin/default markers, Clean Cards and context menus.
- App grid with neutral system-tinted tiles, SF Symbol or monogram glyphs, Running/HDR/pinned/Remote Input/Terminate badges, hidden apps and context menu (Launch/Resume, Pin, Hide, Export `.art`, Share, Demo).
- Real pairing with `moonlight-common-c` (`LiAllocatePairingContext` / `LiNextPairingStep`), pinning, mTLS, RSA-2048 keypair, Apollo PIN + OTP (`otpauth`) and Bonjour discovery of `_nvstream._tcp` hosts; manual add, `art://`, `.art` import and drag & drop.
- `/serverinfo` and `/applist` parsers (Apollo permissions, Server Commands, Virtual Display, `currentgame(uuid)`, zero-width cleanup, fake-app filter).
- Live streaming: `/launch` or `/resume` over HTTPS mTLS, `LiStartConnection`, H.264/HEVC to `AVSampleBufferDisplayLayer`, Opus via libopus and AudioQueue, keyboard/mouse/gamepad input, HUD, pause overlay with Server Commands and Clipboard, Terminate/410, Remote Input, reconnect and clear errors.
- **Demo mode** (badged DEMO): offline abstract Canvas scene with simulated stats, same HUD and pause overlay.
- Settings scene with live search: Appearance (System/Light/Dark, Increase Contrast, Typography Rounded/Classic/Serif, Language EN/FR), Streaming (presets, resolution, frame rate, bitrate, codec, HDR, audio, custom refresh, Virtual Display, scale), Controls, Network & Sync (Bonjour, refresh interval, iCloud Drive mirror), About (self-test, reset).
- Known limits: live streaming and real pairing are implemented and compiled end to end but have not been tested against a physical Sunshine/Apollo host; H.264/HEVC only (no AV1); HDR is requested from the host and shown in the HUD but not rendered in EDR; arm64 build linked against Homebrew `openssl@3` and `opus`, unsigned and non-sandboxed.

## Project layout

| Path | Contents |
|---|---|
| `MoonArc.xcodeproj` | iOS/iPadOS (`MoonArc` scheme) and tvOS (`MoonArc TV` scheme) apps |
| `MoonArc/` | Shared UIKit / Objective-C sources: `Network`, `Stream`, `Input`, `Database`, `Crypto`, `ViewControllers` |
| `MoonArc/ViewControllers/SelfTests/` | In-app validation harness (`MOONARC_SELFTEST=<mode>`), split by area |
| `MoonArc TV/` | tvOS Info.plist, assets and Settings bundle |
| `MoonArcMac.xcodeproj`, `MoonArcMac/` | macOS SwiftUI + AppKit app |
| `moonlight-common/` | `moonlight-common-c` protocol core (submodule) and its Xcode project |
| `MoonArcUITests/` | XCUITest target |

The iOS/tvOS bundle identifier is `org.moonarc.moonarc` (it used to be Moonlight's own identifier, so MoonArc no longer replaces an installed Moonlight). iOS and tvOS treat the new identifier as a new app: a build installed under the old identifier keeps its data, and PCs must be paired again in the new one. Internal storage names inherited from Moonlight (keychain service, Core Data store file names) are unchanged.

## Requirements

- macOS with Xcode 16 or newer (validated with Xcode 27.2).
- iOS/iPadOS 17.0+, tvOS 17.0+ (deployment targets in `MoonArc.xcodeproj`); macOS 15.0+ Apple Silicon for MoonArcMac.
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
2. Download prebuilt iOS/tvOS dependencies:
   ```bash
   python3 setup-deps.py
   ```

### iOS / iPadOS and Apple TV

Open `MoonArc.xcodeproj` in Xcode:
- scheme **MoonArc** for iPhone/iPad,
- scheme **MoonArc TV** for Apple TV.

For a real device, open *Signing & Capabilities*, select your team, and change the bundle identifier.

Command-line simulator builds:
```bash
xcodebuild -project MoonArc.xcodeproj -scheme MoonArc -configuration Debug \
  -sdk iphonesimulator -destination "generic/platform=iOS Simulator" \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build

xcodebuild -project MoonArc.xcodeproj -scheme "MoonArc TV" -configuration Debug \
  -sdk appletvsimulator -destination "generic/platform=tvOS Simulator" \
  -derivedDataPath build-tv CODE_SIGNING_ALLOWED=NO build
```

### macOS

Requirements: Homebrew `openssl@3` and `opus` (`brew install openssl@3 opus`), and the submodules checked out (`git submodule update --init --recursive`).

```bash
xcodebuild -project MoonArcMac.xcodeproj -scheme MoonArcMac -configuration Debug \
  -derivedDataPath build-mac CODE_SIGNING_ALLOWED=NO build
```

Run `build-mac/Build/Products/Debug/MoonArc.app` (or use `--demo --open-demo-stream` to try it offline).

## Self-tests

The repository ships in-app test harnesses triggered by `MOONARC_SELFTEST=<mode>` plus simulator screenshot captures:

- **iOS/iPadOS**: 51 harness modes and 73 canonical snapshots covering navigation, settings dashboard, appearance/typography, streaming simulation, Apollo integrations, `.art` links, pairing, external display, server commands, host customization, haptics, keyboard accessory bar, adaptive bitrate, accessibility and more. Run `./scripts/run_selftests.sh` against a Mac build host (see header for `MAC_HOST` and `UDID` overrides).
- **Apple TV**: `MOONARC_SELFTEST=tv` (138 checks) and 1080p captures in `docs/tv/`. Run `./scripts/run_tv_selftests.sh` (requires the tvOS simulator runtime: `xcodebuild -downloadPlatform tvOS`).
- **macOS**: `MoonArc --selftest` (62 checks: contrast, typography, `art://`, `.art`/launch, `otpauth`, XML parsers, launch URL, crypto, persistence, AVCC, keymap, WoL, demo, EN/FR parity). `MoonArc --audit <dir>` renders additional screen captures for visual QA.

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md).

## License and credits

MoonArc is licensed under the **GNU General Public License v3.0** (see [LICENSE.txt](LICENSE.txt)), inheriting the license of Moonlight iOS and `moonlight-common-c`.

- [moonlight-ios](https://github.com/moonlight-stream/moonlight-ios) and [moonlight-common-c](https://github.com/moonlight-stream/moonlight-common-c): Moonlight Stream (GPL-3.0), the foundation of this client.
- [Sunshine](https://github.com/SunshineStream/Sunshine) and [Apollo](https://github.com/ClassicOldSong/Apollo): open-source game stream hosts; Apollo's Virtual Display, Clipboard, Permissions, Remote Input, Server Commands, OTP pairing, `.art` and appuuid extensions are integrated client-side.
- [Artemis](https://github.com/ClassicOldSong/moonlight-android): feature inspiration for haptics, clipboard, pairing, settings profiles and input options.

Third-party component notices are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
