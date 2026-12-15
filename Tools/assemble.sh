#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
flutter --no-version-check pub get --offline
flutter --no-version-check assemble --output=build/engine -dTargetPlatform=darwin -dTargetFile=lib/main.dart -dBuildMode=release -dDarwinArchs=arm64 -dTreeShakeIcons=true -dDartObfuscation=false -dTrackWidgetCreation=false release_macos_bundle_flutter_assets
