# Install Origon

[Overview](README.md) · [User guide](Origon-Guide.md) · [Build details](DEVELOPMENT.md)

You can [verify the example](README.md#verify-a-file-in-under-a-minute) with Node.js and OpenSSL 3 alone. For the desktop app, use a build you trust or build from this checkout.

## Desktop packages

These are development builds. If you received a package, compare it with its SHA-256 digest from a trusted source. On macOS use `shasum -a 256 Origon-Mac.zip`, on Linux use `sha256sum Origon-Linux-x64.tar.gz`, and on Windows use `Get-FileHash .\Origon-Windows-x64.zip` in PowerShell.

| System | Installation |
| --- | --- |
| macOS 14+ · Apple Silicon | Extract `Origon-Mac.zip` and move `Origon.app` into Applications. The build is ad-hoc signed and has no Apple notarization. If blocked, use the local build below. |
| Linux · x64 | Extract `Origon-Linux-x64.tar.gz`, then run `./Origon-Linux-x64/origon`. Keep the library and data folders together. On Ubuntu 22.04 install `libgtk-3-0 libegl1 libgles2 libgl1-mesa-dri`. |
| Windows · x64 | Extract the entire `Origon-Windows-x64.zip` and open `Origon.exe`. Keep the DLLs and data folder beside it. A Visual C++ x64 runtime may be required. This build has no Windows publisher signature. |

Install Git for local version history. PDF text extraction uses Poppler's `pdftotext` on Linux and Windows. Agent CLIs and Ollama are optional and installed separately.

## Build the Mac app from source

Use an Apple Silicon Mac with Xcode command line tools, Git, Homebrew and the [Flutter SDK](https://docs.flutter.dev/install/archive). The tested SDK is Flutter 3.50.0 with Dart 3.14.0. Origon uses a custom desktop runner.

```sh
git clone https://github.com/supersoniclabsai/origon.git
cd origon
brew install elan-init openssl@3 node python
elan toolchain install "$(cat lean-toolchain)"
bash Tools/build-mac.sh
open build/Origon.app
```

The script builds in the checkout. To install, quit any running copy and drag the app from `build` to Applications. If you use a nonstandard OpenSSL location, set `OPENSSL_PREFIX` to its installation prefix first.

For Linux and Windows source builds, follow the [cross-build steps](DEVELOPMENT.md#linux-and-windows-packages). They currently require separate build hosts and matching Flutter engine archives.

## Make your first proof without an AI account

1. Open **Tools → Sign work**. Enter a sentence, choose **Sign and save** and create a vault when prompted.
2. Check **Signature details** for the public key. Wait for a verified timestamp if you need an independent time.
3. Choose **Export → Signed JSON**. Open **Tools → Verify** and select your export. Keep the JSON private if it contains sensitive content.

**Before using a real project**, review Settings. Automatic Git can initialize a repository and commit locally. Automatic timestamps send hashes to FreeTSA. Your agent may have separate file and network permissions. Use a disposable project for your first run.

## Upgrade and recovery

Back up your encrypted vault from Settings and quit Origon before replacing the app. Run one copy per vault. Keep the passphrase safe. Origon cannot recover it. Use version 2.7 or later after signing a marked prompt. Earlier versions cannot verify the new footer. See [vault locations and backup](Origon-Guide.md#protect-your-vault).
