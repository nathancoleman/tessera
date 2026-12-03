#!/usr/bin/env bash
# Builds build/Tessera.app for Apple silicon and signs it.
#
#   VERSION        CFBundleShortVersionString (default: 0.0.0-dev)
#   BUILD_NUMBER   CFBundleVersion (default: 1)
#   SIGN_IDENTITY  codesign identity; default picks the team's Developer ID Application
#                  certificate, then an Apple Development one, then ad-hoc ("-").
set -euo pipefail
cd "$(dirname "$0")/.."

TEAM_ID="${TEAM_ID:-QB3VJ55WM8}"
VERSION="${VERSION:-0.0.0-dev}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
APP="build/Tessera.app"

if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  identities="$(security find-identity -v -p codesigning 2>/dev/null || true)"
  SIGN_IDENTITY="$(grep "Developer ID Application" <<<"$identities" | grep "($TEAM_ID)" | head -1 | sed -E 's/.*"(.*)"/\1/' || true)"
  if [[ -z "$SIGN_IDENTITY" ]]; then
    SIGN_IDENTITY="$(grep "Apple Development" <<<"$identities" | grep -v "@" | head -1 | sed -E 's/.*"(.*)"/\1/' || true)"
  fi
  SIGN_IDENTITY="${SIGN_IDENTITY:--}"
fi

swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)/Tessera"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Tessera"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD_NUMBER/" Resources/Info.plist >"$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' >"$APP/Contents/PkgInfo"

echo "Signing with: $SIGN_IDENTITY"
if [[ "$SIGN_IDENTITY" == "-" ]]; then
  codesign --force --sign - "$APP"
else
  # Hardened runtime and a secure timestamp are required for notarization.
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
fi
codesign --verify --strict --verbose=2 "$APP"
echo "Built $APP ($VERSION, build $BUILD_NUMBER)"
