#!/bin/zsh
# Builds Tiler.app from the Swift package (works with only the Command Line Tools).
#
#   Scripts/build-app.sh                 # release build, ad-hoc signed
#   SIGN_IDENTITY="Developer ID Application: …" Scripts/build-app.sh
#   CONFIGURATION=debug Scripts/build-app.sh
#
# Output: build/Tiler.app
#
# macOS ties the Accessibility permission to the app's code signature. With ad-hoc
# signing ("-") every rebuild is a new identity, so you may need to toggle Tiler off and
# on again in Privacy & Security › Accessibility after rebuilding. Signing with a stable
# identity avoids this.
set -euo pipefail
cd "${0:A:h}/.."

CONFIGURATION="${CONFIGURATION:-release}"
# Prefer a stable identity so macOS keeps the Accessibility grant across rebuilds:
# $SIGN_IDENTITY if given, else "Tiler Local Signing" (Scripts/setup-signing.sh), else ad-hoc.
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  if security find-certificate -c "Tiler Local Signing" >/dev/null 2>&1; then
    SIGN_IDENTITY="Tiler Local Signing"
  else
    SIGN_IDENTITY="-"
    echo "note: ad-hoc signing — run Scripts/setup-signing.sh once so rebuilds keep the Accessibility permission"
  fi
fi
APP="build/Tiler.app"

swift build -c "$CONFIGURATION" --product Tiler
BIN="$(swift build -c "$CONFIGURATION" --show-bin-path)/Tiler"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Tiler"
cp Tiler/Resources/Info.plist "$APP/Contents/Info.plist"

if [[ ! -f build/AppIcon.icns ]]; then
  swift Scripts/make-icon.swift build/AppIcon.iconset >/dev/null
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Notarization rejects signatures without a secure timestamp; local identities can't use one.
TIMESTAMP="--timestamp=none"
if [[ "$SIGN_IDENTITY" != "-" ]]; then
  # Look the identity up, because it may be given as a certificate hash.
  MATCH="$(security find-identity -v -p codesigning | grep -F -- "$SIGN_IDENTITY" || true)"
  if [[ "$MATCH" == *"Developer ID Application"* ]]; then TIMESTAMP="--timestamp"; fi
fi

codesign --force --options runtime "$TIMESTAMP" \
  --entitlements Tiler/Resources/Tiler.entitlements \
  --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --strict "$APP"
echo "Built $APP ($CONFIGURATION, signed with '$SIGN_IDENTITY')"
