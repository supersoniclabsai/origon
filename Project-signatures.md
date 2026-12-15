# Origon project signatures

## What a recipient can check

A sound claim for the included example is “The signing key committed to this exact README in the second version of Rhythm by the time shown on the FreeTSA token.” The recipient can establish this without access to the other two files. A different claim, such as “I was the first person to imagine this,” needs separate evidence.

| Question | Evidence in Origon 2.5 | Limit |
| --- | --- | --- |
| Did the same key sign the disclosed sequence? | Ed25519 signatures, project ID, sequential version numbers and signed links to prior events | The key holder could export an older prefix or maintain a separate history. |
| Was this exact file included? | SHA-256 over the bytes, signed project root and a Merkle inclusion path | A copy can match after a rename. A changed file cannot pass an exact byte check. |
| When did the record exist? | A verified [RFC 3161 timestamp](https://www.rfc-editor.org/rfc/rfc3161.html) when available | Device dates are self-reported. A token supports existence by its issue time. |
| What did the person contribute? | Optional signed commitment to a decision, test or design choice. An editor save or agent session can link to a separate signed vault event. | A claim can be false, pasted or AI-assisted. The event describes the trigger for a snapshot. |
| Whose key is it? | Compare a previously obtained key using **Compare key** or the independent verifier. | A display name and a public key delivered with a certificate are insufficient to authenticate a person's identity. |
| Was an image reused? | Exact verification and a separate local visual comparison | Visual matches are candidates for review. Neither resemblance nor a missing match establishes copying or originality. |

## Why use a separate certificate?

[Google DeepMind describes SynthID](https://deepmind.google/models/synthid/) as embedding a signal in supported generated media. Its text technique operates on generation probabilities. [OpenAI describes how it combines SynthID and C2PA](https://openai.com/index/advancing-content-provenance/) for supported outputs. Those signals can identify aspects of generation or processing. They do not identify the person who designed a project.

The [C2PA specification](https://spec.c2pa.org/specifications/specifications/2.3/specs/ContentCredentials.html) distinguishes exact cryptographic bindings from softer search signals such as fingerprints. Origon makes the same distinction in its own file format. It leaves source files, model output and original provider metadata intact. This release does not issue C2PA credentials, read or write SynthID, modify model sampling, or upload assets to a detection service.

For eligible still images the app reduces luminance to a 9 by 9 grid, records horizontal and vertical gradients and compares 128 bits. Up to ten differing bits can produce a visual lead. That threshold is a heuristic without calibrated error rates. Cropping, rotation, overlays and low-detail designs can mislead this check. A match cannot upgrade a failed byte comparison.

## Reproduce the example offline

Open **Tools → Verify → Open certificate, signed JSON or receipt** and choose **Rhythm.origon.json**. Both signed versions have timestamps. Use **Check file** with the supplied README.md. A copy with a different name matches. Changing one byte breaks the match. **Compare key** accepts the base64 value in Public-key.txt. The demo key is for a functional check only.

With Node and OpenSSL installed, run the following from the Origon source directory.

```sh
node verify.mjs test/fixtures/Rhythm/Rhythm.origon.json "$(cat test/fixtures/Rhythm/Public-key.txt)" --file test/fixtures/Rhythm/README.md
```

For a real exchange, use a key you trust independently and a verifier you obtained separately. The command checks the signed wrapper, the project history, the bundled timestamps, the selected disclosure and the supplied file. The verifier never opens paths taken from a certificate. The chosen file is the only comparison input. The desktop app also compares complete folders when the sender discloses a full manifest.

## Design and operational limits

- A new version has a random series identifier inherited from its predecessor. A folder path selects its local history. A renamed folder starts another series. The Git ID records the observed checkout, which can contain uncommitted changes. The root binds the covered files on disk.
- The file list is sorted by relative path. Each leaf binds a random salt, byte count, digest, optional visual fingerprint and path. The tree uses the split and domain separation described in [RFC 9162, section 2](https://www.rfc-editor.org/rfc/rfc9162.html#section-2). Origon operates a private tree per snapshot. It does not run a public transparency log.
- The local encrypted vault retains file metadata and statements separately from the public header. Unchanged leaves are shared in the encrypted index. The export includes the signed headers up to the selected version and the disclosure the signer approved. Exported certificates are readable by anyone with the file.
- A scan reads the eligible files and checks their metadata again before recording. It is not an atomic filesystem snapshot. Pause concurrent writers for release evidence. A timestamp authority receives the event digest and sees the connection IP. Provider retention rules remain unchanged.
- Back up the vault before using a new version. Use a single running instance. Older builds do not preserve the private project index when they rewrite the vault. Keep earlier exports for comparison and use version 2.5 or later for vault writes.

## Further layers worth testing

1. Let contributors co-sign the same root with separately verified keys and describe their own roles. This would help collaborators distinguish review, implementation and direction.
2. Let a trusted witness sign a milestone with a fresh challenge, a previous public checkpoint and a verified organization identity. This would make competing histories easier to notice.
3. Offer opt-in C2PA export for supported media while preserving existing signed credentials. Keep remote media checks separate, with an explicit preview of what would leave the device.

These are research directions. None can infer human thought or establish exclusive rights from an artifact alone.
