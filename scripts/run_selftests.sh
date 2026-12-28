#!/usr/bin/env bash
#
# MoonArc — A15.1 full SHADOW_SELFTEST runner.
#
# Runs every selftest harness on the build-mac simulator over SSH, collects the
# <mode>_results.txt files (plus snapshots_manifest.txt), fails on any FAIL or
# missing/incomplete results.
#
# Usage:
#   ./scripts/run_selftests.sh
#   SKIP_BUILD=1 ./scripts/run_selftests.sh
#   UDID=<simulator-udid> RESULTS_DIR=./out ./scripts/run_selftests.sh
#
# Environment overrides (local side):
#   MAC_HOST            SSH host of the Mac (default: build-mac)
#   UDID                Simulator UDID (default: first available iPhone simulator on the Mac)
#   BUNDLE_ID           App bundle id (default: com.moonlight-stream.Moonlight)
#   REMOTE_REPO         Repo path on the Mac (default remote: $HOME/moonarc)
#   REMOTE_DERIVED_DATA DerivedData path on the Mac (default remote: $HOME/moonarc-build)
#   SKIP_BUILD          Set to 1 to reuse the already installed app
#   RESULTS_DIR         Local directory for collected results (default: ./selftest-results)
#
# No secrets are read or written by this script.
#
set -euo pipefail

MAC_HOST="${MAC_HOST:-build-mac}"
UDID="${UDID:-}"
BUNDLE_ID="${BUNDLE_ID:-com.moonlight-stream.Moonlight}"
REMOTE_REPO="${REMOTE_REPO:-}"
REMOTE_DERIVED_DATA="${REMOTE_DERIVED_DATA:-}"
SKIP_BUILD="${SKIP_BUILD:-0}"
RESULTS_DIR="${RESULTS_DIR:-./selftest-results}"

MODES=(
    main settings landscape connect hosts controller accessibility
    addpc pairing discovery apps favorites streaming theme responsive ipad
    i18n onboarding devices sync perf lightmode keyboard network navigation haptics sticks virtualdisplay apollo remoteinput clipboard smartclipboard adaptivebitrate displayfeatures externaldisplay oscinput shortcuts absolutemouse controllerdebug textcommit profiles presets poststream quickmenu perflogs appshortcuts coquette hostcustom servercmds apollolinks snapshots
)

shquote() {
    printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

REMOTE_ENV=""
add_env() {
    REMOTE_ENV="${REMOTE_ENV}$1=$(shquote "$2") "
}
add_env UDID "$UDID"
add_env BUNDLE_ID "$BUNDLE_ID"
add_env SKIP_BUILD "$SKIP_BUILD"
if [ -n "$REMOTE_REPO" ]; then add_env REPO_DIR "$REMOTE_REPO"; fi
if [ -n "$REMOTE_DERIVED_DATA" ]; then add_env DERIVED_DATA "$REMOTE_DERIVED_DATA"; fi

mkdir -p "$RESULTS_DIR"
rm -f "$RESULTS_DIR/"*_results.txt "$RESULTS_DIR/snapshots_manifest.txt" 2>/dev/null || true

TAR_FILE="$(mktemp "${TMPDIR:-/tmp}/moonarc-selftest-results.XXXXXX")"
cleanup() {
    rm -f "$TAR_FILE"
}
trap cleanup EXIT

echo "[run_selftests] host=$MAC_HOST udid=$UDID results=$RESULTS_DIR" >&2

if ! ssh -o BatchMode=yes -o ConnectTimeout=10 "$MAC_HOST" "${REMOTE_ENV}bash -s" > "$TAR_FILE" <<'REMOTE'
set -u
: "${UDID:=}"
if [ -z "$UDID" ]; then
    UDID="$(xcrun simctl list devices available | grep -E '^[[:space:]]+iPhone' | grep -oE '[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}' | head -1 || true)"
fi
: "${BUNDLE_ID:=com.moonlight-stream.Moonlight}"
: "${SKIP_BUILD:=0}"
REPO_DIR="${REPO_DIR:-$HOME/moonarc}"
DERIVED_DATA="${DERIVED_DATA:-$HOME/moonarc-build}"
APP_PATH="$DERIVED_DATA/Build/Products/Debug-iphonesimulator/Moonlight.app"

log() { printf '[run_selftests] %s\n' "$*" >&2; }

if [ "$SKIP_BUILD" != "1" ]; then
    log "building Moonlight (Debug, iphonesimulator) in $REPO_DIR"
    cd "$REPO_DIR" || exit 1
    BUILD_LOG="${TMPDIR:-/tmp}/moonarc-build.$$.log"
    xcodebuild -project Moonlight.xcodeproj -scheme Moonlight -configuration Debug \
        -sdk iphonesimulator -destination "generic/platform=iOS Simulator" \
        -derivedDataPath "$DERIVED_DATA" build >"$BUILD_LOG" 2>&1
    BUILD_STATUS=$?
    if [ "$BUILD_STATUS" -ne 0 ] || ! grep -q "BUILD SUCCEEDED" "$BUILD_LOG"; then
        log "build failed (status=$BUILD_STATUS)"
        tail -n 80 "$BUILD_LOG" >&2
        rm -f "$BUILD_LOG"
        exit 1
    fi
    rm -f "$BUILD_LOG"
else
    log "skipping build (SKIP_BUILD=1)"
fi

if [ ! -d "$APP_PATH" ]; then
    log "app not found: $APP_PATH"
    exit 1
fi

log "booting simulator $UDID"
xcrun simctl boot "$UDID" >/dev/null 2>&1 || true
if ! xcrun simctl bootstatus "$UDID" -b >&2; then
    log "simulator $UDID did not boot"
    exit 1
fi

# A19: keep the main suite in dark appearance for non-regression; lightmode
# temporarily switches the simulator to light and restores dark afterwards.
xcrun simctl ui "$UDID" appearance dark >&2 || log "WARN: could not set dark appearance"

xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
log "installing $APP_PATH"
if ! xcrun simctl install "$UDID" "$APP_PATH" >&2; then
    log "install failed"
    exit 1
fi

CONTAINER="$(xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data 2>/dev/null || true)"
if [ -z "$CONTAINER" ]; then
    # Some simulator versions only create the data container on first launch.
    xcrun simctl launch "$UDID" "$BUNDLE_ID" >&2 || true
    sleep 2
    xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
    CONTAINER="$(xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data 2>/dev/null || true)"
fi
if [ -z "$CONTAINER" ]; then
    log "could not locate app data container"
    exit 1
fi
mkdir -p "$CONTAINER/Documents/selftest"
rm -f "$CONTAINER/Documents/selftest/"*_results.txt "$CONTAINER/Documents/selftest/snapshots_manifest.txt"

results_file() {
    printf '%s/Documents/selftest/%s_results.txt' "$CONTAINER" "$1"
}

wait_timeout() {
    case "$1" in
        settings|devices|sync|virtualdisplay|clipboard|adaptivebitrate|sticks) echo 30 ;;
        responsive|ipad|i18n|perf|lightmode|keyboard|network) echo 30 ;;
        onboarding) echo 45 ;;
        apollo) echo 35 ;;
        remoteinput) echo 45 ;;
        displayfeatures) echo 40 ;;
        externaldisplay) echo 50 ;;
        oscinput) echo 55 ;;
        shortcuts) echo 45 ;;
        absolutemouse|controllerdebug|textcommit) echo 40 ;;
        profiles|presets|poststream) echo 35 ;;
        quickmenu|perflogs) echo 45 ;;
        appshortcuts) echo 55 ;;
        pairing) echo 55 ;;
        coquette) echo 65 ;;
        hostcustom) echo 50 ;;
        servercmds) echo 55 ;;
        smartclipboard) echo 65 ;;
        apollolinks) echo 80 ;;
        navigation) echo 40 ;;
        haptics) echo 25 ;;
        connect|controller|discovery|apps|favorites|streaming) echo 20 ;;
        main|landscape|hosts|theme) echo 15 ;;
        *) echo 15 ;;
    esac
}

run_mode() {
    mode="$1"
    timeout="$(wait_timeout "$mode")"
    rf="$(results_file "$mode")"
    rm -f "$rf"
    log "running $mode (timeout ${timeout}s)"
    xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
    if [ "$mode" = "settings" ]; then
        env SIMCTL_CHILD_SHADOW_PREVIEW_SETTINGS=1 SIMCTL_CHILD_SHADOW_SELFTEST="$mode" \
            xcrun simctl launch "$UDID" "$BUNDLE_ID" >&2
    elif [ "$mode" = "remoteinput" ] || [ "$mode" = "externaldisplay" ] || [ "$mode" = "servercmds" ] || [ "$mode" = "onboarding" ] || [ "$mode" = "smartclipboard" ] || [ "$mode" = "apollolinks" ] || [ "$mode" = "hostcustom" ]; then
        # A23.5/A24.4/A23.6/A31: the harness verifies Coquette (non-gray tokens,
        # palettes, appearance step) and Monochrome; SHADOW_PREVIEW_COQUETTE=1
        # disables the selftest mono forcing so the live switch can be exercised.
        env SIMCTL_CHILD_SHADOW_PREVIEW_COQUETTE=1 SIMCTL_CHILD_SHADOW_SELFTEST="$mode" \
            xcrun simctl launch "$UDID" "$BUNDLE_ID" >&2
    else
        env SIMCTL_CHILD_SHADOW_SELFTEST="$mode" \
            xcrun simctl launch "$UDID" "$BUNDLE_ID" >&2
    fi
    waited=0
    while [ "$waited" -lt "$timeout" ]; do
        if [ -f "$rf" ] && grep -q "SELFTEST_DONE" "$rf" 2>/dev/null; then
            break
        fi
        sleep 1
        waited=$((waited + 1))
    done
    if [ -f "$rf" ] && grep -q "SELFTEST_DONE" "$rf" 2>/dev/null; then
        log "$mode finished"
    else
        log "$mode did not log SELFTEST_DONE within ${timeout}s"
    fi
    # Let trailing async checks/captures flush (responsive also records stream output).
    if [ "$mode" = "responsive" ]; then
        sleep 8
    else
        sleep 2
    fi
    xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
}

run_mode main
run_mode settings
run_mode landscape
run_mode connect
run_mode hosts
run_mode controller

log "accessibility: setting AX content size"
xcrun simctl ui "$UDID" content_size accessibility-extra-extra-extra-large >&2 || \
    log "WARN: could not set accessibility content size"
run_mode accessibility
xcrun simctl ui "$UDID" content_size large >&2 || \
    log "WARN: could not reset content size to large"

run_mode addpc
run_mode pairing
run_mode discovery
run_mode apps
run_mode favorites
run_mode streaming
run_mode theme
run_mode responsive
run_mode ipad
run_mode i18n
run_mode onboarding
run_mode devices
run_mode sync
run_mode perf

log "lightmode: setting light appearance"
xcrun simctl ui "$UDID" appearance light >&2 || log "WARN: could not set light appearance"
run_mode lightmode
log "lightmode: restoring dark appearance"
xcrun simctl ui "$UDID" appearance dark >&2 || log "WARN: could not restore dark appearance"

run_mode keyboard
run_mode network
run_mode navigation
run_mode haptics
run_mode sticks
run_mode virtualdisplay
run_mode apollo
run_mode remoteinput
run_mode clipboard
run_mode smartclipboard
run_mode adaptivebitrate
run_mode displayfeatures
run_mode externaldisplay
run_mode oscinput
run_mode shortcuts
run_mode absolutemouse
run_mode controllerdebug
run_mode textcommit
run_mode profiles
run_mode presets
run_mode poststream
run_mode quickmenu
run_mode perflogs
run_mode appshortcuts
run_mode coquette
run_mode hostcustom
run_mode servercmds
run_mode apollolinks

# A21.4 — try an iPad simulator for a real sidebar capture (150_ipad_sidebar.png).
# The phone `ipad` run above already produced the iPhone tab bar fallback; when
# an iPad simulator is available its capture and results replace that fallback.
IPAD_UDID="$(xcrun simctl list devices available | grep -E '^[[:space:]]+iPad' | grep -oE '[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}' | head -1 || true)"
if [ -n "$IPAD_UDID" ]; then
    log "ipad: trying iPad simulator $IPAD_UDID for 150_ipad_sidebar.png"
    xcrun simctl boot "$IPAD_UDID" >/dev/null 2>&1 || true
    if xcrun simctl bootstatus "$IPAD_UDID" -b >&2; then
        xcrun simctl ui "$IPAD_UDID" appearance dark >&2 || log "WARN: could not set dark appearance on iPad"
        xcrun simctl terminate "$IPAD_UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
        if xcrun simctl install "$IPAD_UDID" "$APP_PATH" >&2; then
            IPAD_CONTAINER="$(xcrun simctl get_app_container "$IPAD_UDID" "$BUNDLE_ID" data 2>/dev/null || true)"
            if [ -z "$IPAD_CONTAINER" ]; then
                xcrun simctl launch "$IPAD_UDID" "$BUNDLE_ID" >&2 || true
                sleep 2
                xcrun simctl terminate "$IPAD_UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
                IPAD_CONTAINER="$(xcrun simctl get_app_container "$IPAD_UDID" "$BUNDLE_ID" data 2>/dev/null || true)"
            fi
            if [ -n "$IPAD_CONTAINER" ]; then
                mkdir -p "$IPAD_CONTAINER/Documents/selftest"
                rm -f "$IPAD_CONTAINER/Documents/selftest/ipad_results.txt" \
                      "$IPAD_CONTAINER/Documents/selftest/150_ipad_sidebar.png"
                env SIMCTL_CHILD_SHADOW_SELFTEST=ipad xcrun simctl launch "$IPAD_UDID" "$BUNDLE_ID" >&2 || true
                iwaited=0
                while [ "$iwaited" -lt 30 ]; do
                    if [ -f "$IPAD_CONTAINER/Documents/selftest/ipad_results.txt" ] && \
                       grep -q "SELFTEST_DONE" "$IPAD_CONTAINER/Documents/selftest/ipad_results.txt"; then
                        break
                    fi
                    sleep 1
                    iwaited=$((iwaited + 1))
                done
                sleep 2
                xcrun simctl terminate "$IPAD_UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
                if [ -f "$IPAD_CONTAINER/Documents/selftest/ipad_results.txt" ] && \
                   grep -q "SELFTEST_DONE" "$IPAD_CONTAINER/Documents/selftest/ipad_results.txt" && \
                   ! grep -q "FAIL" "$IPAD_CONTAINER/Documents/selftest/ipad_results.txt" && \
                   [ -s "$IPAD_CONTAINER/Documents/selftest/150_ipad_sidebar.png" ]; then
                    cp "$IPAD_CONTAINER/Documents/selftest/150_ipad_sidebar.png" \
                       "$CONTAINER/Documents/selftest/150_ipad_sidebar.png"
                    cp "$IPAD_CONTAINER/Documents/selftest/ipad_results.txt" \
                       "$CONTAINER/Documents/selftest/ipad_results.txt"
                    log "ipad: captured 150_ipad_sidebar.png from iPad simulator"
                else
                    log "WARN: iPad sidebar capture incomplete; keeping iPhone fallback"
                fi
            fi
        else
            log "WARN: could not install app on iPad simulator; keeping iPhone fallback"
        fi
    else
        log "WARN: iPad simulator did not boot; keeping iPhone fallback"
    fi
else
    log "ipad: no iPad simulator available; keeping iPhone fallback capture"
fi

run_mode snapshots

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/moonarc-selftest-stage.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT

COPIED=0
for rf in "$CONTAINER/Documents/selftest/"*_results.txt; do
    if [ -f "$rf" ]; then
        cp "$rf" "$STAGE/"
        COPIED=$((COPIED + 1))
    fi
done
if [ -f "$CONTAINER/Documents/selftest/snapshots_manifest.txt" ]; then
    cp "$CONTAINER/Documents/selftest/snapshots_manifest.txt" "$STAGE/"
fi
if [ "$COPIED" -eq 0 ]; then
    log "no result files collected"
    exit 1
fi
log "collected $COPIED result files"
tar -C "$STAGE" -cf - .
REMOTE
then
    echo "[run_selftests] SSH/simulator run failed" >&2
    exit 1
fi

if ! tar -xf "$TAR_FILE" -C "$RESULTS_DIR"; then
    echo "[run_selftests] could not extract collected results" >&2
    exit 1
fi

echo "[run_selftests] checking collected results in $RESULTS_DIR" >&2
FAILED=0
for mode in "${MODES[@]}"; do
    f="$RESULTS_DIR/${mode}_results.txt"
    if [ ! -s "$f" ]; then
        echo "MISSING: ${mode}_results.txt" >&2
        FAILED=1
        continue
    fi
    if ! grep -q "SELFTEST_DONE" "$f"; then
        echo "INCOMPLETE: ${mode}_results.txt has no SELFTEST_DONE marker" >&2
        FAILED=1
    fi
    if grep -n "FAIL" "$f" >&2; then
        echo "FAILED: ${mode}_results.txt contains FAIL" >&2
        FAILED=1
    fi
done

if [ -f "$RESULTS_DIR/snapshots_manifest.txt" ]; then
    if grep -n "FAIL" "$RESULTS_DIR/snapshots_manifest.txt" >&2; then
        echo "FAILED: snapshots_manifest.txt contains FAIL" >&2
        FAILED=1
    fi
elif [ -s "$RESULTS_DIR/snapshots_results.txt" ]; then
    echo "WARN: snapshots_manifest.txt was not collected" >&2
fi

if [ "$FAILED" -ne 0 ]; then
    echo "[run_selftests] FAILED" >&2
    exit 1
fi
echo "[run_selftests] ALL PASS (${#MODES[@]} harnesses)" >&2
