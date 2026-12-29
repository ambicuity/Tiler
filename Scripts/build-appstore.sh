#!/bin/zsh
# Builds the Mac App Store edition: sandboxed, no Accessibility, windows moved by the
# companion "Tiler" shortcut (Scripts/make-shortcut.py).
#
#   Scripts/build-appstore.sh            # sandboxed test build for this Mac
#   PROFILE=path/to/Tiler.provisionprofile Scripts/build-appstore.sh --package
#                                        # signed build/appstore/Tiler.pkg for App Store Connect
#
# Signing the shortcut needs the internet and an iCloud account on this Mac.
set -euo pipefail
cd "${0:A:h}/.."

MODE="${1:-}"
OUT="build/appstore"
APP="$OUT/Tiler.app"
PLIST="$APP/Contents/Info.plist"
# Separate from the direct download, so both can be installed side by side.
STORE_BUNDLE_ID="engineer.riteshrana.tiler"
BUILD=(swift build -c release --product Tiler --scratch-path .build/appstore -Xswiftc -DAPP_STORE)

find_identity() {
  security find-identity -v | awk -F'"' -v kind="$1" 'index($2, kind) == 1 { print $2; exit }'
}

"${BUILD[@]}"
BIN="$("${BUILD[@]}" --show-bin-path)/Tiler"
if nm -u "$BIN" | grep -qE "AXUIElement|AXObserver|AXIsProcessTrusted"; then
  echo "The Store build must not use the Accessibility API." >&2
  exit 1
fi

rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Tiler"
cp Tiler/Resources/Info.plist "$PLIST"
if [[ ! -f build/AppIcon.icns ]]; then
  swift Scripts/make-icon.swift build/AppIcon.iconset >/dev/null
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

plutil -replace CFBundleIdentifier -string "$STORE_BUNDLE_ID" "$PLIST"
plutil -insert NSAppleEventsUsageDescription -string "Tiler uses the Shortcuts app to move and resize windows." "$PLIST"
plutil -insert ITSAppUsesNonExemptEncryption -bool NO "$PLIST"
plutil -insert CFBundleSupportedPlatforms -json '["MacOSX"]' "$PLIST"

python3 Scripts/make-shortcut.py "$OUT/unsigned.shortcut"
shortcuts sign --mode anyone --input "$OUT/unsigned.shortcut" \
  --output "$APP/Contents/Resources/Tiler.shortcut" 2>"$OUT/sign.log" || { cat "$OUT/sign.log" >&2; exit 1; }

ENTITLEMENTS="$OUT/Tiler.entitlements"
cp AppStore/Tiler-AppStore.entitlements "$ENTITLEMENTS"

seal() { # App Store Connect refuses files other users can't read (error 90255).
  /usr/bin/xattr -cr "$APP"
  chmod -R u+rwX,go+rX,go-w "$APP"
  codesign --force "$@" --entitlements "$ENTITLEMENTS" "$APP"
  codesign --verify --strict "$APP"
}

if [[ "$MODE" != "--package" ]]; then
  IDENTITY="$(find_identity "Apple Development")"
  seal --timestamp=none --sign "${IDENTITY:--}"
  echo "Built $APP (sandboxed test build)"
  exit
fi

[[ -f "${PROFILE:-}" ]] || { echo "Set PROFILE to the Mac App Store provisioning profile." >&2; exit 1; }
APP_IDENTITY="$(find_identity "Apple Distribution")"
PKG_IDENTITY="$(find_identity "3rd Party Mac Developer Installer")"
[[ -n "$APP_IDENTITY" && -n "$PKG_IDENTITY" ]] || { echo "The App Store signing certificates are missing." >&2; exit 1; }

security cms -D -i "$PROFILE" > "$OUT/profile.plist"
APP_ID="$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.application-identifier' "$OUT/profile.plist")"
TEAM="$(/usr/libexec/PlistBuddy -c 'Print :TeamIdentifier:0' "$OUT/profile.plist")"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$PLIST")"
[[ "$APP_ID" == "$TEAM.$BUNDLE_ID" ]] || { echo "The profile is for $APP_ID, not $TEAM.$BUNDLE_ID." >&2; exit 1; }
cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
/usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $APP_ID" \
  -c "Add :com.apple.developer.team-identifier string $TEAM" "$ENTITLEMENTS"
seal --options runtime --timestamp --sign "$APP_IDENTITY"
productbuild --component "$APP" /Applications --sign "$PKG_IDENTITY" "$OUT/Tiler.pkg"
pkgutil --check-signature "$OUT/Tiler.pkg" | head -4
echo "Built $OUT/Tiler.pkg"
