#!/bin/bash
# Package the universal build and verify the contents through a read-only mount.
# The default build uses an ad hoc signature. This script does not notarize.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# == 0 ]]; then
    ./build.sh --universal
elif [[ $# != 1 || "$1" != "--package-only" ]]; then
    echo "Usage: Tools/package.sh [--package-only]" >&2
    exit 2
fi
app=".build/universal/Agent Control.app"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
name="Agent-Control-$version-universal.dmg"
out="$PWD/.build/release"
mkdir -p "$out"
stage=$(mktemp -d "$PWD/.build/pack.XXXXXXXX")
mounted=no
cleanup() {
    if [[ "$mounted" = yes ]]; then hdiutil detach "$stage/mount" || return 1; fi
    rm -rf -- "$stage"
}
trap cleanup EXIT
verify_bundle() {
    local root="$1/Contents"
    cmp Info.plist "$root/Info.plist"
    cmp LICENSE "$root/Resources/LICENSE"
    cmp Resources/ko.lproj/Localizable.strings "$root/Resources/ko.lproj/Localizable.strings"
    test -s "$root/Resources/AgentControl.icns"
    test -x "$root/MacOS/AgentControl"
    for arch in arm64 x86_64; do xcrun lipo "$root/MacOS/AgentControl" -verify_arch "$arch"; done
    codesign --verify --strict --all-architectures "$1"
}
verify_bundle "$app"
mkdir "$stage/image" "$stage/mount"
ditto --noextattr --noqtn "$app" "$stage/image/Agent Control.app"
ln -s /Applications "$stage/image/Applications"
hdiutil create -quiet -volname "Agent Control" -fs HFS+ -format UDZO \
    -srcfolder "$stage/image" "$stage/$name"
hdiutil verify -quiet "$stage/$name"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$stage/mount" "$stage/$name"
mounted=yes
verify_bundle "$stage/mount/Agent Control.app"
test "$(readlink "$stage/mount/Applications")" = "/Applications"
cmp "$stage/mount/Agent Control.app/Contents/MacOS/AgentControl" "$app/Contents/MacOS/AgentControl"
hdiutil detach -quiet "$stage/mount"
mounted=no
mv "$stage/$name" "$out/$name"
(cd "$out" && shasum -a 256 "$name" > "$name.sha256" && shasum -a 256 -c "$name.sha256")
echo "Verified $out/$name"
