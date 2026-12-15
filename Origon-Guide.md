# Origon · Desktop guide

## Start a chat

On Apple Silicon, open Origon.app. On Windows x64, extract the entire folder and run Origon.exe. On Linux x64, extract the archive and run `./origon` from its folder. Linux needs GTK 3, EGL, OpenGL ES 2 and working graphics drivers. On Ubuntu, the runtime libraries include libgtk-3-0, libegl1, libgles2 and libgl1-mesa-dri. Windows may need the Microsoft Visual C++ x64 runtime. These are development builds. The Mac version is ad-hoc signed, without Apple notarization. Windows has no publisher signature.

1. Choose **New chat** or press Cmd/Ctrl+N. Select the agent below the message field. **+** opens attachments and context. A new chat also has options for the usage notice and agent settings.
2. Type a message and press Enter. Shift+Enter inserts a line break. An installed agent needs a trusted folder. Use **Open project** or pick the folder when prompted.
3. Review what will be shared. The first time you sign, choose a name and create your local vault. Origon signs each outgoing message before sending and signs each reply on receipt. Both signatures use your local key.
4. Use **Signed** in the conversation header to see the signer, check timestamp status, export a receipt or inspect the full signature details. Hover over a message to copy it. The fingerprint icon copies the prompt with its signature.
5. Switch chats in the sidebar. Each chat and each project’s new message has its own draft. Reopen Origon and unlock to continue. Switch back to the original project to find its drafts. Drag the sidebar edge to resize it. The panel button hides or shows it.

**Tools** opens Sign work, Vault, Verify and Monitor. Use Vault to search across projects or import a chat.

## Drafts and context

- Start with **+ → Add from chat or memory** to attach a saved decision or a compact copy of another conversation. Click an attachment to read or copy it, save it as a project memory, or move or copy it into another chat. The destination keeps any text you already typed. Moving a reference leaves the original signed messages intact. Review what you attach when switching projects or providers.
- In **…**, choose **Copy context** for the clipboard, **New chat from here** to start a branch, or **Copy to chat** to reuse context. Pin an individual message with the pin that appears on hover. **Settings → Use project memory** includes recent and relevant saved decisions by default. Other projects stay separate unless you explicitly attach their content. Changing a decision keeps a signed history. The previous version drops out of automatic recall.
- Drafts save to this device as you type. Unsent text is separate from signed work. Before creating a vault, draft protection depends on access to your operating system account. A temporary encryption key lives beside setup drafts. Creating your vault re-encrypts them with keys derived from the vault key. The Drafts directory also stores attachments, session state and pending timestamp requests. It sits beside Vault.origon and is separate from vault backups. Use one running copy per vault.
- Adjust text size in Settings or with Cmd/Ctrl and +, − or 0. Replies support headings, emphasis, lists, tables, quotes and code. The copy button on code copies the original code. Links copy their address. The renderer makes no network requests for embedded content.

## Work with a project

1. Choose **Open project** or Cmd/Ctrl+O. Click the folder name in the sidebar for **Editor**, **Project brain**, **Memory**, **Switch project** or **Close project**. Open Editor to browse project files.
2. Open files in tabs. Cmd/Ctrl+S saves the file and signs a snapshot. Creating a file in the editor also signs it. If writing succeeds and signing fails, Origon tells you to save again. Changes by other tools or agents are only covered once you save the file in Origon. Use Preview Markdown for a rendered document. Closing a dirty tab needs confirmation. Save before quitting. Unsaved editor buffers live in memory. If another tool changes the file, copy your draft before reopening it. Saving replaces a file and may change filesystem metadata.
3. In **Project brain**, open a document, follow its links, or switch to **Sources** or **Tasks**. The map follows local Markdown links, wiki links such as `[[notes/Protocol|Method]]` and some imports. Select a connected node to refocus. Select the central node to edit. Unconnected sources get a project overview. Drag or zoom the map. Use the download icon to create a Markdown index in the project root. Tasks come from Markdown checkboxes. Selecting a task opens its source line.
4. **Add to chat** uses the selected text, or the current file when nothing is selected. In a wide window the agent can run next to your editor. On a small display a full chat opens. In a new chat, **+ → Context** lets you choose a reference budget, enter an optional title and include related files. Inspect the input preview before sending.
5. Use **Memory** for project decisions. Update a decision to supersede an old version. The earlier signed version remains in history. Search the original text, expand grouped entries, add them to a chat or pin a reply. Memories are scoped by the canonical local folder path. A renamed or moved folder has a new scope. Reopen the original folder to see its previous scope or find the records in **Vault**.

The index is rebuilt when you open a folder and checked for changes approximately every 15 seconds. It skips symbolic links, hidden paths, common build/vendor directories, unsupported formats and some conventional secret filenames. It is limited to 6,000 readable files, 48 MiB total, 1 MiB per file, 60,000 visited entries and 20 directory levels. It does not enforce every .gitignore rule. Open only trusted projects. The whole index stays local. Review suggested excerpts for secrets. A local agent may read additional files under its own permissions.

## Save and review changes

Install Git before you open a trusted project. **Settings → Automatic Git** is on by default. Origon reuses the existing repository, including one in a parent folder. If no repository exists, Origon creates one in your project folder. This step leaves existing files untracked.

- **Editor** signs each save. Origon then commits the file if the signature succeeds.
- **Agent defaults** asks the local agent to identify its changes and report its checks. Clear **Save checked changes to Git** to skip the commit for that turn.
- **Review** and API chats do not trigger commits.

Select **View changes** under an answer to inspect that version. Expand a file to compare the lines. Green marks additions. Red marks removals. Choose **Inline** for a single column.

In the editor, select **View changes and history**. **History** lists up to 20 recent versions for this folder. **Current changes** returns to pending work.

If a commit fails, the edits stay on disk. Review them before you commit them manually. Origon skips tracked files with earlier changes, excluded files and ambiguous reports. It also stops if the branch changes or a check fails.

An agent can misreport a check. Review important changes yourself.

Origon uses local commits and never initiates a push. Repository hooks and installed agents run with their own permissions. Each automatic commit includes an `Origon-Event` reference to the signed prompt or editor snapshot. The reference identifies a record in your vault. Git signing follows your Git configuration.

If Git cannot infer an author, Origon uses `Origon <origon@localhost>` for that commit. If Git requires an explicit identity, configure your name and email first.

## Run an agent

- **My subscription** launches an installed CLI. Configure Codex, Claude Code, Antigravity, Gemini CLI or OpenCode separately in a terminal. Open Settings to see detected executables. Origon sends the signed prompt on standard input and captures returned text. The CLI determines account eligibility, paid API settings, project trust, tools and usage. Review requests read-oriented permissions where supported. Agent defaults can allow edits and commands. Antigravity uses its native permissions. Stop requests cancellation without rolling back edits or provider charges.
- **API key or local model** uses direct APIs or local Ollama. Check the model ID against your account. Keys are held for the unlocked session. API billing is separate from consumer subscriptions.
- **Origon credits** uses a separately configured pilot gateway. Ask your pilot administrator for its origin and token. There is no automatic fallback between accounts. Demo mode simulates usage and returns a test response. No live subscription, payment processor or managed production gateway is included.

Each request is signed before dispatch. Confirm the destination, account and selected input. After dispatch, a failed request remains in the vault. A retry may incur provider charges. A duplicate gateway request is refused, including when its previous result was lost. Check the ledger first. Use **… → New chat from here** to continue with a different provider.

In Review mode, you can opt into sending follow-ups without confirming each one for that chat. This permission is tied to the agent, executable, folder and history limit. Revoke it in **… → Chat context**, lock the vault or quit. Retries, Agent defaults, direct APIs and Origon credits always ask for confirmation.

The context budget limits appended reference characters, excluding the new request, signature footer and anything the agent independently reads. Small, Balanced and Extended allow approximately 4,000, 12,000 and 30,000 characters. Earlier history uses query matches, deterministic excerpts and a binary tree. Explicit references get priority. The input preview shows the text included under the limit. Recent turns receive more room. Excerpts can omit critical details. Reopen the original before relying on them. The synthetic 64-message test compressed 115,958 history characters to 8,749. It did not measure token bills or accuracy.

## Record and verify

Your first signature creates a password-protected local vault. Use a long unique passphrase. The signing key cannot be recovered without the password. Back up the encrypted vault from Settings. Restore into an empty vault location. The desktop app reads the previous Origon vault format. Do not edit the same vault in two running copies.

- macOS uses `~/Library/Application Support/Origon-Local/Vault.origon`.
- Linux uses `$XDG_DATA_HOME/origon/Vault.origon` or `~/.local/share/origon/Vault.origon`.
- Windows uses `%LOCALAPPDATA%\Origon\Vault.origon`.

The app uses Ed25519, SHA-256 and AES-256-GCM with PBKDF2-HMAC-SHA256 at 600,000 iterations. It locks after about 15 minutes of inactivity. Editor drafts are kept in memory behind the lock. Files in your project are ordinary unencrypted files. Locking does not erase clipboard history or external copies.

**Sign work** signs text, code or multiple file descriptors without calling a model. Attached files contribute their names, byte counts and hashes. Keep the originals. Save and sign in the editor also records the text. **Prompt** adds a visible OG1 identifier, destination, usage notice, public key and signature. Anyone can strip or copy this marker. It is not a statistical watermark. A provider may retain submitted material according to its own terms and settings.

For a chat, click **Signed** to export it. Other records have an **Export** menu. Use a receipt to disclose a signed hash, key, record identifier, event count, device time and optional timestamp without the underlying text. Signed JSON includes the full content and permits independent verification. HTML is a readable copy. Use **Verify** or the included Node verifier. Compare the public key through a trusted channel. A self-declared name is not identity verification. The signature attests to the signed bytes under that key. It does not establish originality, grant a patent, bind a provider, prevent training or prove that a model generated a particular answer.

**Settings → Automatic timestamps** is on by default for newly signed events. Origon sends each signed event’s hash to [FreeTSA](https://freetsa.org/) in the background. The service sees your IP address. Message and file contents stay out of this request. Origon verifies the [RFC 3161](https://www.rfc-editor.org/rfc/rfc3161.html) response. During an outage the local signature remains valid and Origon retries pending events while open and unlocked. The timestamp records when the service received the hash. It can be later than the time on your device. To include it on a receipt, check the latest event in **Signed** before exporting. Turning automatic timestamps off clears pending requests and leaves local signing on. Previously saved records are never submitted in bulk.

## Monitor public sources

**Monitor** fetches up to five readable articles each from OpenAI News and Anthropic Research. Matching is local across signed text in the vault. **Compare** accepts pasted material, plain text or selectable PDF text. Linux and Windows need Poppler's pdftotext on PATH for PDFs. Seven-word matches and visible OG1 identifiers are leads. Short, translated or paraphrased passages may be missed. Common phrases and copied identifiers can cause false positives. Reports can contain sensitive excerpts.

The optional [The Stack v3 lookup](https://huggingface.co/spaces/HuggingFaceCode/in-the-stack) sends the supplied GitHub handle to Hugging Face. Dataset inclusion says nothing definitive about any particular model. Weekly checks run when Origon is open and unlocked. The enabled setting, handle and last run time are stored in local preferences alongside the vault. Turn off weekly checks to clear the saved handle. Reports stay in the encrypted vault.

Public feeds and third-party tools can change. This build has no access to providers' private training data, no continuous web crawler and no independent Origon countersignature service.
