# Contributing to Origon

We build tools that let people keep and independently verify a record of their work with AI. We welcome documentation, tests, accessibility improvements, skeptical reviews of the evidence model and code.

## Find a first contribution

- Verify the [sample certificate](README.md#verify-a-file-in-under-a-minute) on a new platform. Report the command, platform and exact failure.
- Add a pair of synthetic snippets to [the comparison tests](test/trace_test.dart). A false positive on unrelated code is just as useful as a missed match.
- Test keyboard navigation or larger text in a narrow window. Include the action and what received focus.

For a change to cryptography, exports, network defaults or automatic edits, open an issue first so we can discuss compatibility and privacy. Use the [private reporting path](SECURITY.md) for vulnerabilities.

## Run locally

Fork the repository when available, or use an authorized branch. Clone your copy and create a short-lived branch from `main`. See [installation](INSTALL.md) for the toolchain.

```sh
git switch -c improve-file-proof
bash Tools/check.sh --quick
```

The quick check runs the Python gateway tests and offline certificate verification. It needs Python 3, Node.js and OpenSSL 3. To run the app suite on an Apple Silicon Mac or Linux x64, install the matching Flutter SDK, Lean through elan, Git and the native build dependencies in [DEVELOPMENT.md](DEVELOPMENT.md).

```sh
bash Tools/check.sh
```

To run a focused test, pass its path to the same script. For example, `bash Tools/check.sh test/trace_test.dart`. Format the Dart files you changed with `dart format`. Regenerate `native/sequence.inc` through `bash Tools/native.sh` when editing the Lean proof. Include the source and generated changes together.

## Submit a pull request

1. Keep one user-visible outcome or technical change per pull request. Describe how to reproduce the original behavior.
2. Include regression coverage. For signing or export work, test valid, modified and older records. Explain any change in who receives data.
3. For UI work, include a screenshot with fictional content and test keyboard navigation, larger text and a compact window. See the [preview command](DEVELOPMENT.md#build-and-test).
4. Run `git diff --check` and review the files before committing. List checks run, platforms covered and anything untested.

Use synthetic fixtures. Never attach personal vaults, provider keys, private prompts or production exports. A signed JSON record can contain the entire conversation.

By submitting changes you agree to license your contribution under the [MIT License](LICENSE). Only contribute material you have the right to share. Preserve third-party notices. Please follow the [code of conduct](CODE_OF_CONDUCT.md).
