<p align="center">
  <img src="Resources/Origon.png" width="92" alt="">
</p>
<h1 align="center">Origon</h1>
<p align="center"><strong>Show how your work came to be.</strong></p>
<p align="center">
  <a href="INSTALL.md">Install</a> ·
  <a href="#verify-a-file-in-under-a-minute">Try a proof</a> ·
  <a href="Origon-Guide.md">User guide</a> ·
  <a href="CONTRIBUTING.md">Contribute</a> ·
  <a href="LICENSE">MIT</a>
</p>

Origon is a desktop workspace for building software with AI. It signs your prompts, the replies you receive and the project versions you save. You keep the signing key. Anyone you choose can check the evidence without an Origon account.

![A developer’s decision about tempo matching alongside an editor save and an agent edit in the Rhythm project](docs/images/project-signatures.png)

## Why we build it

A finished file rarely tells you who proposed an idea, what an agent suggested or which decisions shaped the result. We want everyone who builds with AI to keep a record of their contribution and decide how much of it to share.

Imagine you designed a rhythm matcher. You can show that a specific implementation was in a timestamped version, share your reasoning and keep the rest of the repository private. The recipient can run the verifier themselves.

![Sharing a one-file proof leaves the remaining project paths private](docs/images/file-proof.svg)

## Verify a file in under a minute

With Git, Node.js and OpenSSL 3 installed, try the [Rhythm example](test/fixtures/Rhythm). The verifier runs offline. No Flutter SDK, model key or vault required.

```sh
git clone https://github.com/supersoniclabsai/origon.git
cd origon
demo=test/fixtures/Rhythm
node verify.mjs "$demo/Rhythm.origon.json" "$(cat "$demo/Public-key.txt")" --file "$demo/README.md"
```

Look for **Exact file match** and **Valid project certificate**. Change one byte in a copy of the sample file and run the check against the copy. It should fail. For a real exchange, get the expected public key through a separate trusted channel.

## From request to record

| | What you can do |
| --- | --- |
| [Start a chat](Origon-Guide.md#connect-an-agent) | Use an installed agent, an API account or a local Ollama model. Review the context before sending. |
| [Review the work](Origon-Guide.md#git-and-version-history) | Inspect edits, save decisions, compare versions and keep a local Git history. |
| [Trace a fragment](Traceability.md) | Check a snippet against signed answers and project files, including code with renamed variables. |
| [Share one file](Project-signatures.md) | Prove membership in a signed project version without sharing the other files or chat. |

<p align="center">
  <a href="docs/images/changes.png"><img width="49%" src="docs/images/changes.png" alt="Side-by-side comparison of a change to upload retries"></a>
  <a href="docs/images/certificate.png"><img width="49%" src="docs/images/certificate.png" alt="Independent verification of one disclosed file from Rhythm"></a>
</p>

## What travels with your work

Every new prompt has a marked, signed footer. Origon signs each captured response and the code blocks it renders. For direct agent edits it records the changed files and adds a locator to supported file metadata. **Copy code** uses a separate clipboard format. Both paths leave the code bytes alone.

Git or a text editor may discard extra metadata. You can still check the signed file digest or [compare an edited fragment](Traceability.md#how-edited-code-is-found).

<details>
  <summary>See a comparison after renaming variables</summary>

  ![Origon locating shared code patterns and the original signed response](docs/images/trace.png)

</details>

## Trust and privacy

A signature binds a record to a key. A verified timestamp establishes that a commitment to the record existed by that time. A name is self-declared. Authorship, ownership and copying require more evidence. [See exactly what gets signed](Traceability.md#what-gets-signed).

The encrypted vault lives on your device. The provider you select receives the inputs you send. Automatic timestamps send signed event hashes to FreeTSA, which sees the connection IP. Review the [privacy controls](Origon-Guide.md#keep-a-chat-local) before opening a sensitive project. Full chat exports contain private material.

## Build with us

Origon uses Flutter and custom runners for macOS on Apple Silicon, Linux x64 and Windows x64. Start with [installation](INSTALL.md) or [the contributor guide](CONTRIBUTING.md). We especially welcome independent verifier tests, false-positive examples and desktop accessibility fixes.

[Architecture](DEVELOPMENT.md) · [Report a vulnerability privately](SECURITY.md) · [Third-party notices](THIRD_PARTY.md)

Released under the [MIT License](LICENSE). Copyright © 2026 Supersonic Labs.
