#!/bin/zsh
# Builds, signs, notarizes and packages a release into build/release.
# Usage: TEAM_ID=ABCDE12345 NOTARY_PROFILE=tamarind scripts/release.sh
set -euo pipefail
cd "${0:A:h}/.."

: "${TEAM_ID:?Set TEAM_ID to your Apple Developer team}"
: "${NOTARY_PROFILE:?Set NOTARY_PROFILE to a profile saved with 'xcrun notarytool store-credentials'}"

fail() { print -u2 "error: $1"; exit 1; }

security find-identity -v -p codesigning | grep -q "Developer ID Application.*($TEAM_ID)" \
    || fail "No Developer ID Application certificate for team $TEAM_ID in the keychain"

settings=$(xcodebuild -project App/Tamarind.xcodeproj -scheme Tamarind -configuration Release -showBuildSettings 2>/dev/null)
setting() { print -r -- "$settings" | sed -n "s/^ *$1 = //p" | head -1; }
version=$(setting MARKETING_VERSION)
[[ -n "$(setting SPARKLE_PUBLIC_KEY)" ]] \
    || fail "SPARKLE_PUBLIC_KEY is empty in App/Config/Tamarind.xcconfig; this release could never update itself"

work=build/work
out=build/release
[[ ! -e "$out/Tamarind-$version.zip" ]] || fail "$out/Tamarind-$version.zip already exists; raise the version"
mkdir -p "$work" "$out"

cat > "$work/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>developer-id</string>
<key>signingStyle</key><string>manual</string>
<key>signingCertificate</key><string>Developer ID Application</string>
<key>teamID</key><string>$TEAM_ID</string>
</dict></plist>
PLIST

xcodebuild archive -quiet -project App/Tamarind.xcodeproj -scheme Tamarind \
    -destination 'generic/platform=macOS' -derivedDataPath "$work/derived" -archivePath "$work/Tamarind.xcarchive" \
    CODE_SIGN_IDENTITY="Developer ID Application" DEVELOPMENT_TEAM="$TEAM_ID"
xcodebuild -exportArchive -quiet -archivePath "$work/Tamarind.xcarchive" \
    -exportPath "$work/export" -exportOptionsPlist "$work/export.plist"

app="$work/export/Tamarind.app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" "$work/notarize.zip"
xcrun notarytool submit "$work/notarize.zip" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$app"
spctl --assess --type execute --verbose "$app"

ditto -c -k --keepParent "$app" "$out/Tamarind-$version.zip"
"$work/derived/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast" \
    --download-url-prefix "https://github.com/yigit433/tamarind/releases/download/v$version/" "$out"

print "Upload to the GitHub release v$version: $out/Tamarind-$version.zip and $out/appcast.xml"
