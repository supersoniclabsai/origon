#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
for platform in linux windows; do
  flutter --no-version-check assemble --output=build/"$platform" -dTargetPlatform="$platform-x64" -dTargetFile=lib/main.dart -dBuildMode=release -dTreeShakeIcons=true -dDartObfuscation=false -dTrackWidgetCreation=false kernel_snapshot_program
  id=$(cat build/"$platform"/.last_build_id)
  cp ".dart_tool/flutter_build/$id/app.dill" "build/$platform/app.dill"
done
