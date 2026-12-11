#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
DIST="$ROOT/dist"
APP="$DIST/Fathom.app"
SDK="$(xcrun --show-sdk-path --sdk macosx)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$DIST"

swiftc -O -target arm64-apple-macosx14.0 -sdk "$SDK" -framework AppKit \
  "$ROOT/scripts/GenerateIcon.swift" -o "$DIST/GenerateIcon"
"$DIST/GenerateIcon" "$APP/Contents/Resources/AppIcon.icns" "$DIST/AppIcon-1024.png"

swiftc -parse-as-library -O -target arm64-apple-macosx14.0 -sdk "$SDK" \
  -framework SwiftUI -framework AppKit -framework ServiceManagement -framework SystemConfiguration \
  "$ROOT"/Sources/*.swift \
  -o "$APP/Contents/MacOS/Fathom"

cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/PrivacyInfo.xcprivacy" "$APP/Contents/Resources/PrivacyInfo.xcprivacy"
# Ad-hoc signature, no App Sandbox. Hardened runtime so a later Developer ID
# notarization does not require a different binary shape.
codesign --force --sign - --options runtime --identifier com.mehmetaliakyol.Fathom "$APP"
echo "Built $APP"
codesign -d --entitlements :- "$APP" 2>&1 | head -20
