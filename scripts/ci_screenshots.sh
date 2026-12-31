#!/usr/bin/env bash
#
# MoonArc — preview screenshots on a macOS CI runner (or any Mac with Xcode).
#
# Builds the requested apps, launches their built-in preview modes with demo
# data and saves PNGs to $OUT (default ./preview-shots). With PRINT_BASE64=1
# a downscaled JPEG of every shot is also printed to the log between
# "@@SHOT <name>" / "@@END" markers.
#
# Usage: scripts/ci_screenshots.sh [ios] [tv] [mac]   (default: all three)
#
set -uo pipefail

OUT="${OUT:-$PWD/preview-shots}"
BUNDLE_ID="${BUNDLE_ID:-org.moonarc.moonarc}"
WAIT="${PREVIEW_WAIT:-7}"
mkdir -p "$OUT"
[ "$#" -eq 0 ] && set -- ios tv mac

log() { echo "[shots] $*" >&2; }

first_udid() { # $1 = grep pattern on the device name
    xcrun simctl list devices available | grep -E "$1" | grep -oE '[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}' | head -1
}

shoot() { # udid name env...
    local udid="$1" name="$2"; shift 2
    xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
    env "$@" xcrun simctl launch "$udid" "$BUNDLE_ID" >/dev/null || { log "launch failed: $name"; return 0; }
    sleep "$WAIT"
    xcrun simctl io "$udid" screenshot "$OUT/$name.png" >/dev/null 2>&1 || log "screenshot failed: $name"
    xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
}

for target in "$@"; do
case "$target" in
ios)
    log "building iOS"
    xcodebuild -project MoonArc.xcodeproj -scheme MoonArc -configuration Debug -sdk iphonesimulator \
        -destination "generic/platform=iOS Simulator" -derivedDataPath build CODE_SIGNING_ALLOWED=NO build -quiet || { log "iOS build failed"; continue; }
    UDID="$(first_udid 'iPhone 1[5-9]( Pro)? \(')"
    [ -z "$UDID" ] && UDID="$(first_udid 'iPhone')"
    log "iPhone simulator $UDID"
    xcrun simctl boot "$UDID" >/dev/null 2>&1 || true
    xcrun simctl bootstatus "$UDID" -b >/dev/null 2>&1 || true
    xcrun simctl install "$UDID" build/Build/Products/Debug-iphonesimulator/MoonArc.app
    for style in dark light; do
        xcrun simctl ui "$UDID" appearance "$style" >/dev/null 2>&1 || true
        shoot "$UDID" "ios-hosts-$style" SIMCTL_CHILD_MOONARC_PREVIEW_HOSTS=1 SIMCTL_CHILD_MOONARC_SKIP_ONBOARDING=1
        shoot "$UDID" "ios-apps-$style" SIMCTL_CHILD_MOONARC_PREVIEW_HOST_APPS=1 SIMCTL_CHILD_MOONARC_SKIP_ONBOARDING=1
        shoot "$UDID" "ios-settings-$style" SIMCTL_CHILD_MOONARC_PREVIEW_SETTINGS=1 SIMCTL_CHILD_MOONARC_SKIP_ONBOARDING=1
    done
    shoot "$UDID" "ios-loading-light" SIMCTL_CHILD_MOONARC_PREVIEW_LOADING=1 SIMCTL_CHILD_MOONARC_SKIP_ONBOARDING=1
    xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
    ;;
tv)
    log "building tvOS"
    xcodebuild -project MoonArc.xcodeproj -scheme "MoonArc TV" -configuration Debug -sdk appletvsimulator \
        -destination "generic/platform=tvOS Simulator" -derivedDataPath build-tv CODE_SIGNING_ALLOWED=NO build -quiet || { log "tvOS build failed"; continue; }
    TV="$(first_udid 'Apple TV')"
    if [ -z "$TV" ]; then log "no Apple TV simulator available"; continue; fi
    log "Apple TV simulator $TV"
    xcrun simctl boot "$TV" >/dev/null 2>&1 || true
    xcrun simctl bootstatus "$TV" -b >/dev/null 2>&1 || true
    xcrun simctl install "$TV" "build-tv/Build/Products/Debug-appletvsimulator/MoonArc TV.app"
    for screen in hosts apps settings onboarding empty; do
        shoot "$TV" "tv-$screen" SIMCTL_CHILD_MOONARC_PREVIEW_TV="$screen"
    done
    shoot "$TV" "tv-hosts-light" SIMCTL_CHILD_MOONARC_PREVIEW_TV=hosts SIMCTL_CHILD_MOONARC_PREVIEW_TV_LIGHT=1
    xcrun simctl shutdown "$TV" >/dev/null 2>&1 || true
    ;;
mac)
    log "building macOS"
    brew list openssl@3 >/dev/null 2>&1 || brew install openssl@3 opus >/dev/null
    brew list opus >/dev/null 2>&1 || brew install opus >/dev/null
    xcodebuild -project MoonArcMac.xcodeproj -scheme MoonArcMac -configuration Debug \
        -derivedDataPath build-mac CODE_SIGNING_ALLOWED=NO build -quiet || { log "macOS build failed"; continue; }
    mkdir -p "$OUT/mac"
    ( build-mac/Build/Products/Debug/MoonArc.app/Contents/MacOS/MoonArc --audit "$OUT/mac" & pid=$!
      for _ in $(seq 1 60); do kill -0 $pid 2>/dev/null || break; sleep 1; done
      kill $pid 2>/dev/null || true ) >/dev/null 2>&1
    for f in "$OUT"/mac/*.png; do [ -f "$f" ] && mv "$f" "$OUT/mac-$(basename "$f")"; done
    rmdir "$OUT/mac" 2>/dev/null || true
    ;;
esac
done

ls -la "$OUT" >&2
if [ "${PRINT_BASE64:-0}" = "1" ]; then
    for f in "$OUT"/*.png; do
        [ -f "$f" ] || continue
        small="${f%.png}.small.jpg"
        sips -Z "${SHOT_MAX:-1000}" -s format jpeg -s formatOptions 50 "$f" --out "$small" >/dev/null 2>&1 || continue
        echo "@@SHOT $(basename "${f%.png}")"
        base64 -i "$small"
        echo "@@END"
        rm -f "$small"
    done
fi
