#!/bin/zsh
# Builds, signs and packages a release into build/release/VERSION.
#
#   scripts/release.sh                          signs with Apple Development, not notarized
#   NOTARY_PROFILE=tamarind scripts/release.sh  signs with Developer ID and notarizes
#
# The team comes from TEAM_ID or App/Config/Local.xcconfig. Never release ad hoc signed builds:
# users would lose the Accessibility and Automation access they granted with every update.
set -euo pipefail
cd "${0:A:h}/.."

fail() { print -u2 "error: $1"; exit 1; }

settings=$(xcodebuild -project App/Tamarind.xcodeproj -scheme Tamarind -configuration Release -showBuildSettings 2>/dev/null)
setting() { print -r -- "$settings" | sed -n "s/^ *$1 = //p" | head -1; }
version=$(setting MARKETING_VERSION)
team=${TEAM_ID:-$(setting DEVELOPMENT_TEAM)}
[[ -n "$team" ]] || fail "Set TEAM_ID to your Apple Developer team"
[[ -n "$(setting SPARKLE_PUBLIC_KEY)" ]] \
    || fail "SPARKLE_PUBLIC_KEY is empty in App/Config/Tamarind.xcconfig; this release could never update itself"

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    identity="Developer ID Application" hardened=YES
else
    identity="Apple Development" hardened=NO
fi

out=build/release/$version
[[ ! -e "$out" ]] || fail "$out already exists; raise the version"
work=$(mktemp -d)

xcodebuild archive -quiet -project App/Tamarind.xcodeproj -scheme Tamarind \
    -destination 'generic/platform=macOS' -derivedDataPath "$work/derived" -archivePath "$work/Tamarind.xcarchive" \
    CODE_SIGN_IDENTITY="$identity" DEVELOPMENT_TEAM="$team" ENABLE_HARDENED_RUNTIME=$hardened \
    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO OTHER_CODE_SIGN_FLAGS=--timestamp

app="$work/Tamarind.xcarchive/Products/Applications/Tamarind.app"
codesign --verify --deep --strict "$app"

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    ditto -c -k --keepParent "$app" "$work/notarize.zip"
    xcrun notarytool submit "$work/notarize.zip" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$app"
    spctl --assess --type execute --verbose "$app"
fi

mkdir -p "$out"
ditto -c -k --keepParent "$app" "$out/Tamarind-$version.zip"
"$work/derived/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast" --account tamarind-updates \
    --download-url-prefix "https://github.com/yigit433/tamarind/releases/download/v$version/" "$out"

print "Publish with: gh release create v$version $out/* --title 'Tamarind $version'"
