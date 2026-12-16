# Tracing a fragment with Origon

A signed record can answer a concrete question. Did the holder of this key record these bytes by a given time? A verified independent timestamp supplies the time bound. A separate investigation would be needed to identify who saw the record, how a similar product was developed or whether a model trained on it.

## Start with a sample

Open **Tools → Monitor → Compare**. Paste a sample or choose a file. Click **Compare locally**. Use **View original** to read the earlier prompt and response. The full comparison includes event hashes, available verified times, a SHA-256 digest of the text compared and any matching excerpts. Keep a separate original of the sample. PDF extraction, character decoding and web parsing can change bytes.

| Signal | What to check next |
| --- | --- |
| Exact match | Verify the record, expected public key and original file independently. Check the timestamp on the relevant event. |
| Similar code | Inspect the indicated lines. Compare distinctive behavior, unusual errors and independent alternatives such as shared libraries. |
| Watermark | Trace the identifier to its signed event. A copied or transplanted tag can occur on unrelated text. |
| Shared passage | Check the surrounding paragraph. Common instructions and boilerplate can match. |
| No match | Check scan coverage. Short fragments, translations, heavy rewrites and deleted marks may be missed. |

## What gets signed

Each new chat prompt carries a visible OG1 identifier and an Ed25519 signature over the outbound prompt text, destination, notice and public key. The local event also covers the original message digest and the context supplied by Origon. A completed answer is signed locally with the previous prompt event hash, provider, model setting, captured text and available request metadata. The new file list covers the UTF-8 response and each rendered Markdown code block. Code block hashes use **Copy code** bytes, including indentation, with line endings normalized to LF and the renderer's final newline removed. Keep the full record to verify these bindings. Previous signatures remain unchanged.

The signing key belongs to the vault. Providers do not countersign these records. A CLI may add context or transform responses. This boundary excludes hidden model state, tool streams, failed or interrupted output, unseen intermediate files and changes made outside monitored saves or snapshots. Completed edit sessions can also create a [project certificate](Project-signatures.md).

Export **Signed → Full record** from a chat. Treat it as confidential because it includes the conversation and context. Run the offline verifier from the source folder with Node.js and OpenSSL 3. Obtain the expected public key independently.

```sh
node verify.mjs chat.json "$EXPECTED_PUBLIC_KEY" --file fragment.dart
```

Changing a byte breaks the match with that fingerprint. A receipt omits the content and cannot perform this check. Use the local comparison for edited samples.

## Automatic marks

Each new prompt, including a short command, pasted code or JSON, carries an invisible 96-bit locator at the end of the usage notice in the signed footer. It comes from the first 24 hex characters of the event hash. Changing the marked footer invalidates the prompt signature. Earlier records and their retries keep their exact wire format. Use Origon 2.7 or later for vaults and records with the new footer.

**Copy code** and a reply's **Copy message** write an additional clipboard format. For a signed file or code block the locator is the first 24 hex characters of SHA-256 over the UTF-8 sequence `origon/artifact/1\n<event hash>\n<file digest>`. For a displayed excerpt such as a reply with the change report hidden, the locator refers to the event instead. **Paste** in Compare requests this extra format explicitly. Pasting plain text elsewhere leaves the code unchanged. Some applications preserve only the text.

Before and after a local CLI run, Origon compares supported project sources. A changed or new file contributes its relative path under `workspace/`, byte length and SHA-256 digest to the signed answer. This also works when automatic Git is off. If the run is interrupted while the vault is still unlocked, Origon attempts a separate signed note linking observed changes to the prompt. Concurrent edits by other programs cannot be attributed to the agent. The comparison skips hidden, excluded, unsupported and linked paths. A moving project, read error or a source scan exceeding 4,096 files or 512 MiB can prevent capture. The app reports scan failures. A project version covers additional file types.

After signing, Origon checks the digest again against the open file and attempts to store `OGM1-` and the locator in filesystem metadata. It uses `ai.supersoniclabs.origon.v1` on macOS APFS or HFS volumes, `user.ai.supersoniclabs.origon.v1` on Linux and the `Origon.Mark.v1` alternate stream on Windows volumes that support named streams. The default data stream is opened read-only. Multi-link files, read-only volumes and unsupported filesystems may have only a signed vault record. Metadata is replaceable and can be lost in Git, an editor save or a file transfer. A surviving marker on changed content is a lead. A full record can reveal relative paths and chat context. Choose a selective certificate for sharing one file.

## Optional repeated marks

**Settings → Repeat marks in prose** inserts a random 96-bit locator into eligible prose before signing. It uses a fixed sequence of Unicode separators and variation selectors, repeated at spaced word boundaries up to eight times. The ID contains no name or email. The visible signature footer still exposes a public key. The filter skips multiline and many structured inputs. It cannot classify every command or language. This extra repetition starts off because extra characters affect tokenization and may be removed or displayed by other tools. A retry reuses the signed message.

Use the fingerprint icon on a code block or answer to create a **review copy** with an event locator. Eligible prose uses the Unicode representation. Other copies use trailing spaces and tabs on the first and every eighth subsequent nonempty line. These copies can change behavior, particularly in multiline strings and shell scripts. Never execute a review copy. Use **Copy code** for development. Origon never inserts the review marker into project files. The locator can link copies of the same event and cannot identify who shared it.

A local model rewriting requests could change intent and complicate verification. A provider-side [generation watermark](https://www.anthropic.com/news/claude-text-watermark) uses a different trust boundary. Neither a phrasing style nor a removable character sequence enforces a no-training instruction. See [Unicode source code handling](https://unicode.org/reports/tr55/).

## How edited code is found

The local matcher uses an adaptation of [winnowing](https://plg.uwaterloo.ca/~migod/846/papers/moss-sigmod03.pdf). It skips common comments and whitespace, normalizes literals and assigns numbers to identifiers within each 14-token window. It preserves repeated identifier patterns, selected keywords and operators. It selects short SHA-256 fingerprints over groups of five windows. A lead requires three or more distinct aligned patterns covering at least 24 tokens. Positions refer to the compared text. The heuristic lexer can misinterpret language-specific syntax. The [Stanford MOSS guidance](https://theory.stanford.edu/`aiken/moss/) explains why similarity needs interpretation.

- Comparison checks up to 32,000 code tokens per text. Word matching looks for seven consecutive words. The local report shows up to 50 shortcuts and keeps the full list in **Full comparison**.
- Project indexing covers newly added or changed supported source files up to 192 KiB each, with a 1 MiB read budget and 12,000 selected patterns per version. Existing unchanged files from older builds may have only exact fingerprints. Index hints stay in the encrypted vault, outside exported project proofs. Verify the original file against the signed root.
- Public scans currently fetch up to five articles each from OpenAI News and Anthropic Research. They compare extracted text locally. They cannot search the whole web, provider logs or training sets. A mark cannot phone home. No private prompts are used as search queries.

## Reduce disclosure

For confidential work use a trusted local server, set `OLLAMA_NO_CLOUD=1` on the Ollama process and restart it as described in the [Ollama FAQ](https://docs.ollama.com/faq). Enable **Settings → Ollama only** and begin a new chat. Origon sends only the model name to the local model inspection endpoint first. It rejects other provider routes, explicit cloud aliases, remote metadata and unrecognized local weight paths. It uses loopback, bypasses HTTP proxies and refuses redirects. A malicious or misconfigured server could still relay data. Use network isolation where required. This setting does not control external programs, clipboard use, monitoring or timestamp requests.

For hosted work, record the exact contract and account configuration in effect. Anthropic describes [consumer choices and safety exceptions](https://privacy.claude.com/en/articles/10023580-is-my-data-used-for-model-training) and [commercial defaults and feedback exceptions](https://privacy.claude.com/en/articles/7996868-is-my-data-used-for-model-training). Check [Claude Code usage](https://code.claude.com/docs/en/data-usage) against the login actually used. Retention, training permission and confidentiality are separate questions.

## If a similar product appears

1. Back up the encrypted vault, signed JSON, signed project versions and Git history. Keep original human drafts, choices, rejected designs and edits.
2. Preserve account settings, provider request IDs, applicable terms, recipients and access logs. Distinguish evidence of submission from evidence of subsequent access.
3. Capture the public URL, observation date and original files. Record hashes before editing anything. Preserve earlier releases and public prior art as well.
4. Identify the specific expression or confidential implementation in question. Check alternative explanations. A similar concept and a later release alone cannot establish copying. Ask qualified counsel before accusing someone or disclosing confidential material.


## Public record and legal limits

Research snapshot for the product team, 16 December 2026. This is general information. The applicable law, account, agreements, versions of the terms and evidence matter.

- [Anthropic consumer terms](https://www.anthropic.com/legal/consumer-terms), [Anthropic commercial terms](https://www.anthropic.com/legal/commercial-terms) and [OpenAI terms](https://openai.com/policies/terms-of-use/) address rights between the customer and the provider. An assignment of whatever rights a provider holds cannot guarantee exclusive rights against others. In the US, the [Copyright Office's analysis](https://www.copyright.gov/ai/Copyright-and-Artificial-Intelligence-Part-2-Copyrightability-Report.pdf) distinguishes human creative contributions from generation based on prompting alone.
- In Brazil, [Law 9,610, articles 8 and 11](https://www.planalto.gov.br/ccivil_03/leis/l9610.htm) separates abstract ideas and methods from protected expression and addresses human authorship. [Law 9,609, articles 2, 4 and 6](https://www.planalto.gov.br/ccivil_03/leis/l9609.htm) addresses software, employment arrangements and similarities arising from functional requirements. Confidential business information may raise distinct issues under [Law 9,279, article 195, XI–XII](https://www.planalto.gov.br/ccivil_03/leis/l9279.htm). Discuss preservation of observable web evidence by notarial record under [Civil Procedure Code article 384](https://www.planalto.gov.br/ccivil_03/_ato2015-2018/2015/lei/l13105.htm) with local counsel.
- [Public speculation about Claude](https://www.reddit.com/r/vibecoding/comments/1suziaw/can_claude_steal_your_ideas/) and [claims about open-source feature overlap](https://www.reddit.com/r/ClaudeAI/comments/1tayk1l/can_we_acknowledge_that_anthropic_watches_open/) do not establish access to private prompts. This review found no public judgment establishing that Anthropic took a private user's product idea from a chat and launched it.
- In *Bartz v. Anthropic*, the US district court distinguished training on the facts before it from downloading and retaining pirated books for a library. The dispute concerned books. See the [Copyright Office case summary](https://www.copyright.gov/fair-use/summaries/Bartz-v-Anthropic-PBC-787-F-Supp-3d-1007-ND-Cal-2025.pdf) and [settlement administrator](https://www.anthropiccopyrightsettlement.com/).
- In [*Trinidad v. OpenAI*, order of January 5, 2026](https://law.justia.com/cases/federal/district-courts/california/candce/4%3A2025cv06328/453685/74/), the court dismissed a user's claims with prejudice. Among other issues it found insufficient allegations of reasonable secrecy measures under the terms at issue. That US decision concerns a particular complaint and contract.
