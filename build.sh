#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
case "${1:-}" in
    "") arches=("$(uname -m)") ;;
    --universal) arches=(arm64 x86_64) ;;
    *) echo "Usage: $0 [--universal]" >&2; exit 2 ;;
esac
app=".build/Agent Control.app"
if [[ "${1:-}" == --universal ]]; then
    # Keep release artifacts separate from local builds and stale bundle contents.
    app=".build/universal/Agent Control.app"
    mkdir -p .build/universal
    rm -rf -- "$app"
fi
mkdir -p .build/modules .build/AppIcon.iconset "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
cp LICENSE "$app/Contents/Resources/"
plutil -lint Resources/ko.lproj/Localizable.strings
mkdir -p "$app/Contents/Resources/ko.lproj" "$app/Contents/Resources/en.lproj"
cp Resources/ko.lproj/Localizable.strings "$app/Contents/Resources/ko.lproj/"
touch "$app/Contents/Resources/en.lproj/Localizable.strings"
sdk=$(xcrun --sdk macosx --show-sdk-path)
swiftc -module-cache-path .build/modules Tools/Icon.swift -o .build/icon
.build/icon .build/AppIcon.iconset
iconutil -c icns .build/AppIcon.iconset -o "$app/Contents/Resources/AgentControl.icns"
slices=()
for arch in "${arches[@]}"; do
    target="$arch-apple-macosx$MACOSX_DEPLOYMENT_TARGET"
    out=".build/$arch"
    mkdir -p "$out"
    echo "Building $target"
    clang -target "$target" -isysroot "$sdk" -O2 -Wall -c Sources/Host.c -o "$out/host.o"
    swiftc -target "$target" -sdk "$sdk" -O -whole-module-optimization -swift-version 5 \
        -file-prefix-map "$PWD=." -module-cache-path .build/modules -parse-as-library \
        -import-objc-header Sources/Host.h Sources/*.swift "$out/host.o" -lsqlite3 -o "$out/AgentControl"
    slices+=("$out/AgentControl")
done
# Tests and screenshot fixtures link the native object.
cp ".build/$(uname -m)/host.o" .build/host.o
exe="$app/Contents/MacOS/AgentControl"
if [[ ${#slices[@]} -gt 1 ]]; then
    xcrun lipo -create "${slices[@]}" -output "$exe"
    for arch in arm64 x86_64; do xcrun lipo "$exe" -verify_arch "$arch"; done
else
    cp "${slices[0]}" "$exe"
fi
codesign --force --sign - --options runtime --identifier io.github.soontobemil.agent-control "$app"
codesign --verify --strict --all-architectures "$app"
echo "Verified $app"
