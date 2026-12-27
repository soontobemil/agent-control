#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
app=".build/Agent Control.app"
mkdir -p .build/modules .build/AppIcon.iconset "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
plutil -lint Resources/ko.lproj/Localizable.strings
mkdir -p "$app/Contents/Resources/ko.lproj" "$app/Contents/Resources/en.lproj"
cp Resources/ko.lproj/Localizable.strings "$app/Contents/Resources/ko.lproj/"
touch "$app/Contents/Resources/en.lproj/Localizable.strings"
clang -O2 -Wall -c Sources/Host.c -o .build/host.o
swiftc -module-cache-path .build/modules Tools/Icon.swift -o .build/icon
.build/icon .build/AppIcon.iconset
iconutil -c icns .build/AppIcon.iconset -o "$app/Contents/Resources/AgentControl.icns"
swiftc -O -whole-module-optimization -swift-version 5 -parse-as-library -module-cache-path .build/modules -import-objc-header Sources/Host.h Sources/*.swift .build/host.o -lsqlite3 -o "$app/Contents/MacOS/AgentControl"
codesign --force --sign - --identifier io.github.soontobemil.agent-control "$app"
codesign --verify --strict "$app"
echo "Verified $app"
