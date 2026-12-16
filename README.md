<p align="center">
  <img src="Resources/Origon.png" width="90" alt="">
</p>

<h1 align="center">Origon</h1>

<p align="center">A signed history of what you build with AI.</p>

<p align="center">
  <a href="Origon-Guide.md">Desktop guide</a> ·
  <a href="Project-signatures.md">How verification works</a> ·
  <a href="DEVELOPMENT.md">Build and test</a>
</p>

Origon is a desktop workspace for macOS, Linux and Windows. Use your coding agents, edit files and record design decisions in one place. Origon signs prompts, replies and project versions with your local key. You can later show that a particular file belonged to a signed version without sharing the rest of the project.

![Project signatures in Origon showing a design decision, an agent edit and an editor save in the same version history](docs/images/project-signatures.png)

## Try a file proof

The [Rhythm example](test/fixtures/Rhythm) contains two signed versions. The second covers three files. The certificate discloses one of them, `README.md`. You can verify it offline with Node.js and OpenSSL 3, without installing Flutter or connecting an AI account.

```sh
git clone https://github.com/supersoniclabsai/origon.git
cd origon
demo=test/fixtures/Rhythm
node verify.mjs "$demo/Rhythm.origon.json" "$(cat "$demo/Public-key.txt")" --file "$demo/README.md"
```

The verifier checks both timestamps, the links between versions and the exact bytes of the disclosed file. A renamed copy still matches. Changing a single byte breaks the match.

In the desktop app, open **Tools → Verify**, select [Rhythm.origon.json](test/fixtures/Rhythm/Rhythm.origon.json) and use **Check file** with the [sample README](test/fixtures/Rhythm/README.md). For real projects, get the expected public key from the signer through a separate trusted channel.

<details>
  <summary>View the sample certificate</summary>

  ![Verified certificate for Rhythm version 2, including two timestamps and the disclosed README](docs/images/certificate.png)

</details>

## Work on a project

1. **Open a trusted folder.** Origon indexes supported files locally. Automatic Git is on by default. It reuses an existing repository or initializes one if needed. Review [Git behavior](Origon-Guide.md#git-and-version-history) before opening a shared checkout.
2. **Choose an agent.** Connect an installed CLI such as Codex, Claude Code or Gemini CLI, use an API key, or run a local model through Ollama. Review the destination and attached context before sending. [Agent setup](Origon-Guide.md#connect-an-agent)
3. **Record your contribution.** Editor saves and completed local agent edit sessions can create signed versions. Open the project menu and choose **Project signatures → Sign version** to capture external changes or describe a decision in your own words.
4. **Share selectively.** Export a certificate with no file names, prove one file, or include the full list of covered paths and fingerprints. Source contents and chats stay out of the certificate. [Export options](Origon-Guide.md#share-a-project-certificate)

## Trace a fragment

Open **Tools → Monitor → Compare** and paste a fragment. Origon checks signed responses, code blocks and project versions locally. **View original** lets you inspect the linked prompt and answer. Review [watermarks, provider controls and evidence limits](Traceability.md) before sharing a report.

![A local comparison finding similar code after a variable rename](docs/images/trace.png)

## What a signature establishes

A valid signature links an exact record to a key. An independently verified timestamp supports that the record existed by the indicated time. Signing names and contribution statements are self-declared. The evidence alone cannot establish identity, human authorship, exclusive ownership or whether a provider retained a request.

The encrypted vault stays on your device. With automatic timestamps enabled, FreeTSA receives each signed event's hash and sees the connection IP. Your selected agent or provider receives the inputs you send. [Privacy and verification limits](Project-signatures.md)

## Development

Origon 2.6 uses Flutter, native desktop runners and a C library. The [developer guide](DEVELOPMENT.md) covers Apple Silicon builds, Linux and Windows x64 packaging, Lean proofs and the test suite. The [credits gateway](gateway/README.md) is an optional pilot.

Use one running instance per vault. Back up the vault before upgrading. Builds older than 2.5 can discard the private project index when saving.
