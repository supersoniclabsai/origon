#!/bin/bash
set -euo pipefail
mkdir -p wdist/data ldist/lib ldist/data
cp windows-x64/flutter_windows.dll wdist/
cp linux-x64/libflutter_linux_gtk.so ldist/lib/
gcc -O2 -fPIC -shared native/core.c native/Stamp.c native/mark.c -o ldist/lib/liborigon.so -l:libcrypto.a -ldl -pthread
g++ -O2 -Ilinux-x64 linux/runner.cc -o ldist/origon -Lldist/lib '-Wl,-rpath,$ORIGIN/lib' -lflutter_linux_gtk $(pkg-config --libs --cflags gtk+-3.0)
x86_64-w64-mingw32-gcc-posix -O2 -static -shared -Wl,--export-all-symbols -Imingw64/include native/core.c native/Stamp.c native/mark.c -o wdist/origon_core.dll mingw64/lib/libcrypto.a -lcrypt32 -lws2_32 -ladvapi32 -luser32 -lbcrypt -lgdi32 -lssp
x86_64-w64-mingw32-windres windows/icon.rc -O coff -o icon.o
x86_64-w64-mingw32-g++-posix -O2 -static -mwindows -municode -Iwindows-x64 windows/runner.cpp icon.o windows-x64/flutter_windows.dll.lib -o wdist/Origon.exe -lcomdlg32 -lole32 -luser32 -lshell32 -ladvapi32

cp Resources/Origon.png ldist/data/
