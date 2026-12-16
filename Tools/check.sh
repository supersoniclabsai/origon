#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
demo=test/fixtures/Rhythm
python3 -B -m unittest discover -s gateway
node verify.mjs "$demo/Rhythm.origon.json" "$(cat "$demo/Public-key.txt")" --file "$demo/README.md"
if [[ "${1:-}" == "--quick" ]]; then exit 0; fi
flutter --no-version-check pub get --enforce-lockfile
bash Tools/native.sh
dart analyze lib test
flutter --no-version-check test --no-pub "$@"
