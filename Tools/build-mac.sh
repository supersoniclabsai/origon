#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -sm)" != "Darwin arm64" ]]; then
  echo "This build requires an Apple Silicon Mac. See DEVELOPMENT.md." >&2
  exit 1
fi
export OPENSSL_PREFIX="${OPENSSL_PREFIX:-$(brew --prefix openssl@3)}"
flutter --no-version-check pub get --enforce-lockfile
bash Tools/native.sh
bash Tools/assemble.sh
bash Tools/mac.sh
echo 'Built build/Origon.app'
