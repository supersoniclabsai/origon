#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
app=build/Origon.app/Contents
mkdir -p "$app"/{MacOS,Resources,Frameworks}
swiftc -parse-as-library -swift-version 5 -O -F build/engine -framework FlutterMacOS -Xlinker -rpath -Xlinker @executable_path/../Frameworks macos/Runner.swift -o "$app/MacOS/Origon"
cp macos/Info.plist "$app/"
cp LICENSE THIRD_PARTY.md Resources/*.txt Resources/Origon.icns "$app/Resources/"
cp build/liborigon.dylib "$app/Frameworks/"
for f in FlutterMacOS App; do
  ditto "build/engine/$f.framework" "$app/Frameworks/$f.framework"
  codesign --force --sign - "$app/Frameworks/$f.framework"
done
codesign --force --sign - "$app/Frameworks/liborigon.dylib"
codesign --force --sign - build/Origon.app
codesign --verify --strict --deep build/Origon.app
