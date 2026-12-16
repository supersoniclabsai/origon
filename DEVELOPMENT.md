# Developing Origon

[Overview](README.md) · [Desktop guide](Origon-Guide.md) · [Project signatures](Project-signatures.md)

[Installation](INSTALL.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)

## Architecture

- `lib/provenance.dart` handles project versions and selective file proofs. `lib/visual_match.dart` supports local image comparisons. `lib/proof_ui.dart` presents signing, disclosure and verification.

- `lib/start.dart` renders the bundled desktop guide and chooses draft prompts from local project state. A suggestion never calls a provider. The composer shows any attached excerpts before the user sends them.

- `lib/practice.dart` adds engineering defaults to signed project prompts. Explicit requests and project instructions guide design decisions. Origon leaves project instructions in place.
- `lib/versioning.dart` uses the Git executable and a temporary index. It checks the branch, paths, staging area and patch before committing. It keeps hooks enabled. The agent reports its own checks. Origon does not execute commands from a model response.
- `lib/changes.dart` reads file statistics and parses patches. `lib/change_ui.dart` renders the file comparison and history. See [Save and review changes](Origon-Guide.md#git-and-version-history).

- `lib/notebook.dart` and `lib/session.dart` provide device-local draft persistence, scaling and background timestamp retries. The desktop entry point enables the time service. Tests use a disconnected widget by default. Verified evidence is attached to the exact event hash under the write queue, even when a new reply has arrived.
- `lib/context_ui.dart` manages reference transfers. `lib/prose.dart` uses a local Markdown syntax tree for replies and previews.

- `lib/chat_ui.dart` implements composition, messages and on-demand signature details. `lib/shell.dart` and `lib/art.dart` implement the single sidebar, project menu and shared styles. Fonts are Allo with ss02, Lilex and a Keyline subset from upstream revision 613a1e1f156fcd707c6884830d49d8180b8396e5, including additional project-specific glyphs. Font licenses are in Resources.
- `lib/project_ui.dart`, `lib/studio.dart` and `lib/brain.dart` handle source tabs, explicit saves, the project graph, task extraction and scoped history. The index is an in-memory cache. No embedding provider runs on file changes.
- `lib/agents.dart` provides subprocess and HTTP adapters. The harness keeps work asynchronous across threads. CLI tool calls, permission enforcement, billing and additional file reads remain with the CLI. Origon records signed requests and returned text, plus Git HEAD where available. It does not intercept provider internals or attest every intermediate operation.
- `lib/engine.dart`, `native/` and `Proofs/` implement the vault, event verification, receipts and timestamp checks. The vault serializes writes, checks for external edits and replaces the encrypted file via a temporary file. Unlock checks all records. Large collections will cost more memory and write time because each save rewrites the encrypted snapshot.
- `lib/monitor.dart` compares downloaded sources against local text. `gateway/` holds the separate admin-managed subscription pilot. Demo mode needs only Python.

- `lib/file_marks.dart` compares eligible sources at CLI boundaries. `native/mark.c` checks file identity and the expected digest before writing a locator outside the source data. The desktop runners offer separate plain-text and Origon clipboard formats. See [traceability](Traceability.md#automatic-marks).

## Build and test

This release has custom desktop runners. Use the scripts here. The default Flutter-generated Xcode, CMake and Visual Studio workspaces are not included.

For a quick check run `bash Tools/check.sh --quick`. The full `bash Tools/check.sh` runs the native build, analysis and app tests on Apple Silicon or Linux x64. Linux test builds use the OpenSSL development library and a C compiler. On Ubuntu install `build-essential libssl-dev git python3 nodejs openssl` plus Flutter and elan. A Linux test build produces the native test library only. Follow the packaging section for complete desktop runners.

Install Git for the integration tests. Install the pinned Lean version with elan and install OpenSSL 3 with the Homebrew formula `openssl@3`. The build used Flutter 3.50 with Dart 3.14, the engine revision recorded by the matching SDK, Lean from lean-toolchain, macOS on Apple Silicon, Xcode command line tools, OpenSSL 3, Python 3 and Node for verifier tests.

```sh
flutter pub get
bash Tools/native.sh
dart analyze lib test
flutter test --no-pub
python3 -B -m unittest discover -s gateway
node verify.mjs test/time.json
bash Tools/assemble.sh
bash Tools/mac.sh
open build/Origon.app
```

Set `OPENSSL_PREFIX` if OpenSSL is outside Homebrew's Apple Silicon path. Tools/native.sh compiles Lean and extracts the two unboxed functions for native/core.c. This is a local ad-hoc build. Public distribution requires a release signing and notarization pipeline. Run `ORIGON_PREVIEW=1 flutter test --update-goldens` for previews in build using a temporary fictional project.

### Linux and Windows packages

1. Run the Mac build above for common assets, then `bash Tools/kernels.sh`. Each target must have its own kernel. Dart folds OS checks at compile time.
2. On Linux x86_64, use Linux and Windows x64 release engine archives matching the Flutter engine. This build used 371f77202a73e8dff57a8b3bff75bca55c090aee. Unpack into linux-x64/ and windows-x64/ alongside this project. The files expected are listed in Tools/cross-native.sh and Tools/package-cross.sh.
3. Use GCC, GTK 3 development headers, pkg-config, static Linux OpenSSL, MinGW-w64 POSIX and a matching mingw64/include and mingw64/lib/libcrypto.a. Provide Wine 10 and Xvfb for the Windows snapshot tool. Set `ICU_DATA` to the engine icudtl.dat. Copy the Mac build assets and target kernels preserving the build/ paths. Run `bash Tools/package-cross.sh`. You may run the Windows snapshot command separately under Wine 10 on another machine with the same paths.
4. Distribute ldist and wdist whole. Smoke-test on the real deployment target before release. The engineering builds use the GTK and Win32 embedding APIs directly. They are portable folders, without an installer, auto-updater or publisher signature.

### Verification boundary

The Lean theorem in Proofs/Sequence.lean covers event order, slot number, equality of the metadata and predecessor checks supplied by the caller. It does not prove the Dart decoder, compilation chain, cryptography, TSA, identity, memory relevance or model output. Verify an exported record, minimized receipt or signed prompt using Node and a separately trusted public key.

```sh
node verify.mjs record.json "EXPECTED_PUBLIC_KEY"
```

OpenSSL with RFC 3161 support is needed for stamped events. A receipt vouches for a signing key's commitment to a final event hash. The full JSON is needed to reconstruct the event history. Review the signed JSON separately before sharing.

## Design references

Clubin informed the panel layout, fonts and Keyline treatment. Origon uses an original Flutter implementation. [T3 Code](https://github.com/pingdotgg/t3code) informed editor and agent coexistence. [OpenCode](https://opencode.ai/docs/console/harnesses/) informed provider choices. [Unreal Agent](https://github.com/unreallabsai/unreal-agent) informed asynchronous work and context accounting. The project index and memory adapt ideas from [OptMem](https://github.com/VictorTaelin/OptMem). Origon uses its own deterministic excerpts and preserves signed originals until deletion. It does not install OptMem, copy its source or change any project agent instructions.
