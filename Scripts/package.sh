#!/bin/zsh
# With no arguments, create an ad-hoc local build. Distribution requires
# an existing Developer ID Application identity and notarytool profile.
set -euo pipefail
cd "${0:A:h:h}"
mode=${1:-local}
if [[ "$mode" == distribution ]]; then
    : "${CUE_SIGN_IDENTITY:?Set CUE_SIGN_IDENTITY to the Developer ID Application identity}"
    : "${CUE_NOTARY_PROFILE:?Set CUE_NOTARY_PROFILE to your notarytool Keychain profile}"
    identity="$CUE_SIGN_IDENTITY"
    timestamp="--timestamp"
elif [[ "$mode" == local ]]; then
    identity="-"
    timestamp="--timestamp=none"
else
    echo 'Usage: Scripts/package.sh [local|distribution]' >&2
    exit 1
fi
# Only public client identifiers belong in a release. Parse an allowlist
# instead of executing a .env file or copying it into the bundle.
google_id="${CUE_GOOGLE_CLIENT_ID:-}"
linear_id="${CUE_LINEAR_CLIENT_ID:-}"
if [[ -r .env ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
        value="${line#*=}"
        value="${value%$'\r'}"
        case "$line" in
            CUE_GOOGLE_CLIENT_ID=*) google_id="${google_id:-$value}" ;;
            CUE_LINEAR_CLIENT_ID=*) linear_id="${linear_id:-$value}" ;;
        esac
    done < .env
fi
if [[ -n "$google_id" && ! "$google_id" =~ '^[A-Za-z0-9_-]+\.apps\.googleusercontent\.com$' ]]; then
    echo "Expected a public Google Desktop client ID in .env." >&2
    exit 1
fi
if [[ -n "$linear_id" && ( "$linear_id" == lin_* || ${#linear_id} -gt 256 || ! "$linear_id" =~ '^[A-Za-z0-9_-]{4,}$' ) ]]; then
    echo "Expected a public Linear OAuth client ID in .env." >&2
    exit 1
fi
mkdir -p dist .build
work=$(mktemp -d "$PWD/.build/package.XXXXXXXX")
mkdir -p "$work/image"
xcodebuild -quiet -project Cue.xcodeproj -scheme Cue -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath .build \
    -archivePath "$work/Cue.xcarchive" \
    "CUE_GOOGLE_CLIENT_ID=$google_id" "CUE_LINEAR_CLIENT_ID=$linear_id" \
    'ARCHS=arm64 x86_64' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO archive
app="$work/image/Cue.app"
ditto "$work/Cue.xcarchive/Products/Applications/Cue.app" "$app"
[[ "$(plutil -extract CUE_GOOGLE_CLIENT_ID raw "$app/Contents/Info.plist")" == "$google_id" ]]
[[ "$(plutil -extract CUE_LINEAR_CLIENT_ID raw "$app/Contents/Info.plist")" == "$linear_id" ]]
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
base="Cue-$version"
if [[ "$mode" == local ]]; then base="$base-local"; fi
for arch in arm64 x86_64; do lipo "$app/Contents/MacOS/Cue" -verify_arch "$arch"; done
codesign --force --options runtime "$timestamp" --entitlements Config/Cue.entitlements \
    --sign "$identity" "$app"
codesign --verify --deep --strict --verbose=2 "$app"
if [[ "$mode" == distribution ]]; then
    ditto -c -k --keepParent "$app" "$work/Cue.zip"
    xcrun notarytool submit "$work/Cue.zip" --keychain-profile "$CUE_NOTARY_PROFILE" --wait
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    spctl --assess --type execute --verbose "$app"
fi
ln -s /Applications "$work/image/Applications"
image="$work/$base.dmg"
hdiutil create -quiet -format UDZO -fs HFS+ -volname Cue -srcfolder "$work/image" "$image"
if [[ "$mode" == distribution ]]; then
    codesign --sign "$identity" --timestamp "$image"
    xcrun notarytool submit "$image" --keychain-profile "$CUE_NOTARY_PROFILE" --wait
    xcrun stapler staple "$image"
    xcrun stapler validate "$image"
    spctl -a -t open --context context:primary-signature -v "$image"
fi
hdiutil verify "$image" >/dev/null
mkdir -p "$work/mounted"
if diskutil image attach --help >/dev/null 2>&1; then
    diskutil image attach --readOnly --nobrowse --mountPoint "$work/mounted" "$image" >/dev/null
else
    hdiutil attach -readonly -nobrowse -mountpoint "$work/mounted" "$image" >/dev/null
fi
function eject_cue_image {
    diskutil eject "$work/mounted" >/dev/null || hdiutil detach "$work/mounted" >/dev/null
}
trap eject_cue_image EXIT
codesign --verify --deep --strict "$work/mounted/Cue.app"
test -L "$work/mounted/Applications"
cmp "$work/mounted/Cue.app/Contents/MacOS/Cue" "$app/Contents/MacOS/Cue"
eject_cue_image
trap - EXIT
if [[ -e dist/Cue.app ]]; then mv dist/Cue.app "$work/previous-build.app"; fi
ditto "$app" dist/Cue.app
mv "$image" "dist/$base.dmg"
(cd dist && shasum -a 256 "$base.dmg" > "$base.dmg.sha256" && shasum -a 256 -c "$base.dmg.sha256")
echo "$PWD/dist/$base.dmg"
