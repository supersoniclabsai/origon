#!/bin/bash
# Run in the project root of a Linux x86_64 build machine with Wine, Xvfb,
# matching Flutter artifacts and the OS-specific kernels generated on macOS.
set -eu
bash Tools/cross-native.sh
./linux-x64/gen_snapshot --snapshot_kind=app-aot-elf --strip --elf=ldist/lib/libapp.so build/linux/app.dill
xvfb-run -a wine windows-x64/gen_snapshot.exe --snapshot_kind=app-aot-elf --strip --elf=wdist/data/app.so build/windows/app.dill
for dir in wdist ldist; do
 cp -R build/engine/App.framework/Versions/A/Resources/flutter_assets "$dir/data/"
 cp "${ICU_DATA:?Point ICU_DATA at the engine icudtl.dat}" "$dir/data/icudtl.dat"
 cp LICENSE THIRD_PARTY.md Resources/LICENSE-*.txt "$dir/"
done
cp windows-x64/LICENSE.windows_flutter.md wdist/
cp linux-x64/LICENSE.flutter_gtk.md ldist/

