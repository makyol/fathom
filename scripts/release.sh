#!/bin/zsh
# Developer ID release: sign, notarize, staple, zip. Needs the identity in the login keychain
# and a notarytool profile named fathom-notary.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
APP="$ROOT/dist/Fathom.app"
IDENTITY="Developer ID Application: Mehmet Ali Akyol (U22NGK4DZU)"
PROFILE="fathom-notary"

zsh "$ROOT/scripts/build.sh" >/dev/null
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
ZIP="$ROOT/dist/Fathom-$VERSION.zip"

codesign --force --options runtime --timestamp --sign "$IDENTITY" --identifier com.mehmetaliakyol.Fathom "$APP"
codesign --verify --strict --verbose=2 "$APP"

ditto -c -k --keepParent "$APP" "$ROOT/dist/notarize.zip"
xcrun notarytool submit "$ROOT/dist/notarize.zip" --keychain-profile "$PROFILE" --wait
rm -f "$ROOT/dist/notarize.zip"

xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
spctl --assess --type execute --verbose=4 "$APP"
echo "Ready: $ZIP"
