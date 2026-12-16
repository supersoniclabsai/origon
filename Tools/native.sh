#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
lean -DwarningAsError=true -c build/sequence.c Proofs/Sequence.lean
python3 Tools/extract.py build/sequence.c native/sequence.inc
if [[ "$(uname -s)" == "Linux" ]]; then
  cc -O2 -fPIC -shared native/core.c native/Stamp.c native/mark.c -o build/liborigon.so -lcrypto
  exit 0
fi
SSL=${OPENSSL_PREFIX:-/opt/homebrew/opt/openssl@3}
clang -arch arm64 -mmacosx-version-min=14.0 -O2 -I"$SSL/include" -dynamiclib native/core.c native/Stamp.c native/mark.c "$SSL/lib/libcrypto.a" -Wl,-dead_strip -Wl,-install_name,@rpath/liborigon.dylib -o build/liborigon.dylib
