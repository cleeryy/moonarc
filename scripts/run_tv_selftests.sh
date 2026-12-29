#!/usr/bin/env bash
#
# MoonArc TV — A35 tvOS build + SHADOW_SELFTEST=tv + simulator screenshots.
#
# Runs on the Mac build host over SSH (same remote repo/derived data as the iOS
# script). It:
#   1. builds the "Moonlight TV" scheme (Debug by default, appletvsimulator)
#   2. finds or creates an Apple TV 4K (3rd gen, 1080p) simulator named
#      "MoonArc TV" (requires the tvOS simulator runtime, see below)
#   3. installs the app fresh and runs SHADOW_SELFTEST=tv until TV_SELFTEST_DONE
#   4. collects Documents/selftest/tv_results.txt
#   5. launches preview modes and saves 1080p PNGs via `simctl io screenshot`:
#      tv-hosts.png, tv-apps.png, tv-settings.png, tv-typography.png,
#      tv-streaming.png, tv-empty.png, tv-onboarding.png
#
# Requirements on the Mac:
#   - Xcode with tvOS SDK + tvOS simulator runtime. Install the runtime once:
#       xcodebuild -downloadPlatform tvOS
#   - the tvOS-capable repo at $REMOTE_REPO (default $HOME/moonarc)
#
# Usage:
#   ./scripts/run_tv_selftests.sh
#   SKIP_BUILD=1 ./scripts/run_tv_selftests.sh
#   TV_UDID=<simulator-udid> SHOTS_DIR=./docs/tv ./scripts/run_tv_selftests.sh
#
# Environment overrides (local side):
#   MAC_HOST            SSH target (default: build-mac)
#   MAC_SSH_KEY         Optional SSH identity (default ~/.ssh/id_ed25519 if present)
#   TV_UDID             Apple TV simulator UDID (default: auto-find/create "MoonArc TV")
#   TV_DEVICE_NAME      Simulator name when auto-creating (default "MoonArc TV")
#   BUNDLE_ID           App bundle id (default com.moonlight-stream.Moonlight)
#   REMOTE_REPO         Repo path on the Mac (default remote $HOME/moonarc)
#   TV_DERIVED_DATA     DerivedData path on the Mac (default remote $HOME/moonarc-build-tv)
#   SKIP_BUILD          Set to 1 to reuse the installed app
#   SHOTS_DIR           Local output dir for screenshots (default ./docs/tv)
#   RESULTS_DIR         Local output dir for tv_results.txt (default ./tv-selftest-results)
#   TV_PREVIEW_WAIT     Seconds to wait before each screenshot (default 4)
#
set -euo pipefail

MAC_HOST="${MAC_HOST:-build-mac}"
MAC_SSH_KEY="${MAC_SSH_KEY:-$HOME/.ssh/id_ed25519}"
TV_UDID="${TV_UDID:-}"
TV_DEVICE_NAME="${TV_DEVICE_NAME:-MoonArc TV}"
BUNDLE_ID="${BUNDLE_ID:-com.moonlight-stream.Moonlight}"
REMOTE_REPO="${REMOTE_REPO:-}"
TV_DERIVED_DATA="${TV_DERIVED_DATA:-}"
SKIP_BUILD="${SKIP_BUILD:-0}"
SHOTS_DIR="${SHOTS_DIR:-./docs/tv}"
RESULTS_DIR="${RESULTS_DIR:-./tv-selftest-results}"
TV_PREVIEW_WAIT="${TV_PREVIEW_WAIT:-4}"

SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=10)
if [ -n "$MAC_SSH_KEY" ] && [ -f "$MAC_SSH_KEY" ]; then
    SSH_OPTS+=(-i "$MAC_SSH_KEY")
fi

shquote() {
    printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

REMOTE_ENV=""
add_env() { REMOTE_ENV="${REMOTE_ENV}$1=$(shquote "$2") "; }
add_env TV_UDID "$TV_UDID"
add_env TV_DEVICE_NAME "$TV_DEVICE_NAME"
add_env BUNDLE_ID "$BUNDLE_ID"
add_env SKIP_BUILD "$SKIP_BUILD"
add_env TV_PREVIEW_WAIT "$TV_PREVIEW_WAIT"
if [ -n "$REMOTE_REPO" ]; then add_env REPO_DIR "$REMOTE_REPO"; fi
if [ -n "$TV_DERIVED_DATA" ]; then add_env DERIVED_DATA "$TV_DERIVED_DATA"; fi

mkdir -p "$RESULTS_DIR" "$SHOTS_DIR"
STREAM_FILE="$(mktemp "${TMPDIR:-/tmp}/moonarc-tv-stream.XXXXXX")"
cleanup() { rm -f "$STREAM_FILE"; }
trap cleanup EXIT

echo "[run_tv_selftests] host=$MAC_HOST bundle=$BUNDLE_ID" >&2

if ! ssh "${SSH_OPTS[@]}" "$MAC_HOST" "${REMOTE_ENV}bash -s" > "$STREAM_FILE" <<'REMOTE'
set -u
: "${TV_UDID:=}"
: "${TV_DEVICE_NAME:=MoonArc TV}"
: "${BUNDLE_ID:=com.moonlight-stream.Moonlight}"
: "${SKIP_BUILD:=0}"
: "${TV_PREVIEW_WAIT:=4}"
REPO_DIR="${REPO_DIR:-$HOME/moonarc}"
DERIVED_DATA="${DERIVED_DATA:-$HOME/moonarc-build-tv}"

log() { printf '[tv] %s\n' "$*" >&2; }
die() { printf '[tv] ERROR: %s\n' "$*" >&2; exit 1; }

cd "$REPO_DIR" || die "repo not found: $REPO_DIR"
APP_PATH="$DERIVED_DATA/Build/Products/Debug-appletvsimulator/Moonlight TV.app"

if [ "$SKIP_BUILD" != "1" ]; then
    log "building Moonlight TV (Debug, appletvsimulator) in $REPO_DIR"
    BUILD_LOG="${TMPDIR:-/tmp}/moonarc-tv-build.$$.log"
    xcodebuild -project Moonlight.xcodeproj -scheme "Moonlight TV" -configuration Debug \
        -sdk appletvsimulator -destination "generic/platform=tvOS Simulator" \
        -derivedDataPath "$DERIVED_DATA" CODE_SIGNING_ALLOWED=NO build >"$BUILD_LOG" 2>&1
    BUILD_STATUS=$?
    if [ "$BUILD_STATUS" -ne 0 ] || ! grep -q "BUILD SUCCEEDED" "$BUILD_LOG"; then
        tail -n 100 "$BUILD_LOG" >&2
        rm -f "$BUILD_LOG"
        die "tvOS build failed (status=$BUILD_STATUS)"
    fi
    rm -f "$BUILD_LOG"
else
    log "skipping build (SKIP_BUILD=1)"
fi

[ -d "$APP_PATH" ] || die "app not found: $APP_PATH (build first)"
command -v xcrun >/dev/null || die "xcrun not found"

TV_RUNTIME_LINE="$(xcrun simctl list runtimes 2>/dev/null | grep -i "tvOS" | grep -v -i "unavailable" | head -1)"
if [ -z "$TV_RUNTIME_LINE" ]; then
    die "no tvOS simulator runtime installed. Run on the Mac: xcodebuild -downloadPlatform tvOS"
fi

if [ -z "$TV_UDID" ]; then
    TV_UDID=$(xcrun simctl list devices available | grep "$TV_DEVICE_NAME (" | head -1 | sed -E 's/.*\(([A-F0-9-]{36})\).*/\1/')
fi
if [ -z "$TV_UDID" ]; then
    RUNTIME_ID=$(printf '%s' "$TV_RUNTIME_LINE" | sed -E 's/.*(com\.apple\.CoreSimulator\.SimRuntime\.[^ ]+).*/\1/')
    DEVICE_TYPE="com.apple.CoreSimulator.SimDeviceType.Apple-TV-4K-3rd-generation-1080p"
    log "creating simulator '$TV_DEVICE_NAME' ($DEVICE_TYPE / $RUNTIME_ID)"
    TV_UDID=$(xcrun simctl create "$TV_DEVICE_NAME" "$DEVICE_TYPE" "$RUNTIME_ID") || die "could not create Apple TV simulator"
fi
log "using Apple TV simulator $TV_UDID"

log "booting simulator"
xcrun simctl boot "$TV_UDID" >/dev/null 2>&1 || true
if ! xcrun simctl bootstatus "$TV_UDID" -b >/dev/null 2>&1; then
    die "simulator $TV_UDID did not boot"
fi

log "installing $APP_PATH"
xcrun simctl terminate "$TV_UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
xcrun simctl uninstall "$TV_UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
xcrun simctl install "$TV_UDID" "$APP_PATH" || die "install failed"

CONTAINER="$(xcrun simctl get_app_container "$TV_UDID" "$BUNDLE_ID" data 2>/dev/null || true)"
[ -n "$CONTAINER" ] || die "could not locate app data container"
RESULTS="$CONTAINER/Documents/selftest/tv_results.txt"
rm -f "$RESULTS"

log "running SHADOW_SELFTEST=tv"
SIMCTL_CHILD_SHADOW_SELFTEST=tv xcrun simctl launch "$TV_UDID" "$BUNDLE_ID" >/dev/null || die "launch failed"
DONE=0
for _ in $(seq 1 40); do
    if [ -f "$RESULTS" ] && grep -q "TV_SELFTEST_DONE" "$RESULTS"; then DONE=1; break; fi
    sleep 0.5
done
if [ "$DONE" != "1" ]; then
    xcrun simctl terminate "$TV_UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
    die "tv selftest did not complete (missing $RESULTS)"
fi
sleep 0.4
xcrun simctl terminate "$TV_UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true

log "collecting selftest results + screenshots"
TMPDIR_SHOTS="${TMPDIR:-/tmp}/moonarc-tv-shots.$$"
rm -rf "$TMPDIR_SHOTS"
mkdir -p "$TMPDIR_SHOTS"
cp "$RESULTS" "$TMPDIR_SHOTS/tv_results.txt"

capture() {
    name="$1"; screen="$2"; extra="${3:-}"
    xcrun simctl terminate "$TV_UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
    env SIMCTL_CHILD_SHADOW_PREVIEW_TV="$screen" $extra xcrun simctl launch "$TV_UDID" "$BUNDLE_ID" >/dev/null || return 1
    sleep "$TV_PREVIEW_WAIT"
    xcrun simctl io "$TV_UDID" screenshot "$TMPDIR_SHOTS/${name}.png" >/dev/null 2>&1 || return 1
    xcrun simctl terminate "$TV_UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
    [ -s "$TMPDIR_SHOTS/${name}.png" ]
}

for spec in "tv-hosts:hosts" "tv-apps:apps" "tv-settings:settings" "tv-typography:typography" "tv-streaming:streaming" "tv-empty:empty" "tv-onboarding:onboarding"; do
    name="${spec%%:*}"; screen="${spec##*:}"
    log "preview screenshot $name ($screen)"
    capture "$name" "$screen" || die "failed to capture $name"
done

echo "__TV_STREAM_BEGIN__"
for f in "$TMPDIR_SHOTS"/*; do
    base="$(basename "$f")"
    echo "FILE:$base"
    base64 < "$f" || true
done
rm -rf "$TMPDIR_SHOTS"
echo "__TV_STREAM_END__"
REMOTE
then
    echo "[run_tv_selftests] remote run failed" >&2
    exit 1
fi

python3 - "$STREAM_FILE" "$RESULTS_DIR" "$SHOTS_DIR" <<'PY'
import base64, os, re, sys
stream_path, results_dir, shots_dir = sys.argv[1:4]
lines = open(stream_path, 'r', errors='replace').read().splitlines()
start = end = None
for i, l in enumerate(lines):
    if l.strip() == '__TV_STREAM_BEGIN__':
        start = i + 1
    elif l.strip() == '__TV_STREAM_END__':
        end = i
        break
if start is None or end is None:
    print('[run_tv_selftests] ERROR: missing stream markers (SSH banner/transport issue?)', file=sys.stderr)
    sys.exit(1)
current = None
chunks = {}
for l in lines[start:end]:
    if l.startswith('FILE:'):
        current = l[5:].strip()
        chunks[current] = []
    elif current is not None:
        chunks[current].append(l)
written = []
for name, chunk in chunks.items():
    data = base64.b64decode(''.join(chunk))
    if name.endswith('.txt'):
        out = os.path.join(results_dir, name)
    else:
        out = os.path.join(shots_dir, name)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, 'wb') as fh:
        fh.write(data)
    written.append(out)
os.makedirs(results_dir, exist_ok=True)
os.makedirs(shots_dir, exist_ok=True)
print('[run_tv_selftests] wrote:')
for path in written:
    print('  ' + path)

results_path = os.path.join(results_dir, 'tv_results.txt')
if not os.path.exists(results_path):
    print('[run_tv_selftests] ERROR: tv_results.txt missing from stream', file=sys.stderr)
    sys.exit(1)
text = open(results_path, 'r', errors='replace').read()
if 'TV_SELFTEST_DONE' not in text:
    print('[run_tv_selftests] ERROR: TV_SELFTEST_DONE missing', file=sys.stderr)
    sys.exit(1)
fails = [l for l in text.splitlines() if l.startswith('FAIL')]
summary = [l for l in text.splitlines() if l.startswith('TV_SELFTEST_SUMMARY')]
if fails:
    print('[run_tv_selftests] FAIL lines:\n' + '\n'.join(fails), file=sys.stderr)
    sys.exit(1)
if not summary or not re.search(r'fail=0\b', summary[-1]):
    print('[run_tv_selftests] ERROR: selftest summary not clean: ' + (summary[-1] if summary else 'missing'), file=sys.stderr)
    sys.exit(1)
for required in ['tv-hosts.png', 'tv-apps.png', 'tv-settings.png', 'tv-typography.png', 'tv-streaming.png', 'tv-empty.png', 'tv-onboarding.png']:
    p = os.path.join(shots_dir, required)
    if not os.path.exists(p) or os.path.getsize(p) == 0:
        print('[run_tv_selftests] ERROR: missing screenshot ' + p, file=sys.stderr)
        sys.exit(1)
print('[run_tv_selftests] ' + summary[-1])
print('[run_tv_selftests] PASS')
PY
