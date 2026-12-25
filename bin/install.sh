#!/bin/zsh
# Builds Season42 from this checkout and installs it on your iPhone and Apple Watch.
#
#   ./bin/install.sh
#
# The build number is the number of commits behind HEAD, so Settings ▸ About and a crash
# report say which build a device is running: "1.0 (197)" rather than "1.0 (1)" every time.
# It is handed to xcodebuild and never written to the project. Both apps are given it.
#
# It installs whatever is checked out and never fetches or switches branch; it says so when
# that is not a clean, up-to-date main. The devices are the one paired iPhone and the one
# paired Apple Watch; with several of either, name one with IPHONE=<udid> or WATCH=<udid>.
#
# Exit 0: both devices have the build. 1: at least one does not.
set -euo pipefail
cd "${0:A:h}/../app"

export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
DERIVED=$PWD/DerivedData   # gitignored, and kept so the next build is incremental
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

die() { echo "install.sh: $1" >&2; exit 1; }

# device <iPhone|appleWatch> — the UDID of the one paired physical device of that type.
device() {
  local -a found
  found=(${(f)"$(jq -r --arg type "$1" '.result.devices[]
    | select(.hardwareProperties.reality == "physical"
        and .hardwareProperties.deviceType == $type
        and .connectionProperties.pairingState == "paired")
    | .hardwareProperties.udid' "$TMP/devices.json")"})
  case ${#found} in
    0) die "no paired $1 found" ;;
    1) echo $found[1] ;;
    *) die "several paired devices of type $1, so name one with IPHONE= or WATCH=: $found" ;;
  esac
}

# install <name> <udid> <path to .app>
install() {
  if xcrun devicectl device install app --device "$2" --timeout 280 "$3" >"$TMP/$1.log" 2>&1; then
    echo "$1: installed"
  else
    echo "$1: FAILED" >&2
    cat "$TMP/$1.log" >&2
    return 1
  fi
}

xcrun devicectl list devices --json-output "$TMP/devices.json" >/dev/null
IPHONE=${IPHONE:-$(device iPhone)}
WATCH=${WATCH:-$(device appleWatch)}

BUILD=$(git rev-list --count HEAD)
[[ -z "$(git status --porcelain)" ]] || echo "Note: there are uncommitted changes, and they go into this build."
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || echo "Note: this is not origin/main as last fetched."
echo "Building $BUILD from $(git log -1 --format='%h %s')"

if ! xcodebuild -project Season42.xcodeproj -scheme Season42 -configuration Debug \
    -destination "platform=iOS,id=$IPHONE" -derivedDataPath "$DERIVED" \
    -allowProvisioningUpdates CURRENT_PROJECT_VERSION=$BUILD build >"$TMP/build.log" 2>&1; then
  grep -E "error:" "$TMP/build.log" >&2 || tail -30 "$TMP/build.log" >&2
  die "the build failed"
fi

# The Watch App is inside the iPhone app. Installing it directly as well saves waiting for
# the iPhone to pass it on.
APP=$DERIVED/Build/Products/Debug-iphoneos/Season42.app
install iPhone "$IPHONE" "$APP" & phone=$!
install Watch "$WATCH" "$APP/Watch/Season42 Watch.app" & watch=$!
failed=0
wait $phone || failed=1
wait $watch || failed=1
(( failed == 0 )) || die "build $BUILD is not on every device"
echo "Build $BUILD is on both devices."
