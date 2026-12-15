# Origon · Desktop guide

## Start a chat

Origon signs each prompt and reply on this device. Your AI provider receives what you send.

1. Select **New chat** or press Cmd/Ctrl+N.
2. Choose an agent below the message field. Local agents need a trusted project folder.
3. Write your request or pick a suggestion. Use **+** to attach context.
4. Press Enter. Review the destination and included text before you confirm.
5. Create your local vault when prompted. Keep the password somewhere safe.

Choose **Signed** above the chat to check timestamps or export a receipt. To sign work without a model, select **Tools → Sign work**.

## Use suggestions

An empty chat shows up to three suggestions. Select one to fill the message field. Edit the text and review the attachment chips. You decide when to send it.

- With a project open, Origon can suggest a review of your saved file. **Prioritize tasks** uses up to 12 unchecked Markdown tasks.
- **Continue last chat** attaches a compact copy of the latest completed chat in this project. **Review decisions** uses up to four recent project memories when memory is on.
- Attach a source to see options for summaries and open questions. Attach a second source to compare them.

Origon chooses suggestions on this device. It does not send anything to a model to generate them. Select an attachment to inspect it. Use **Review input** in the confirmation to check what your provider will receive.

## Manage chat context

- Start with **+ → Add from chat or memory** to attach a saved decision or a compact copy of another conversation. Click an attachment to read or copy it, save it as a project memory, or move or copy it into another chat. The destination keeps any text you already typed. Moving a reference leaves the original signed messages intact. Review what you attach when switching projects or providers.
- In **…**, choose **Copy context** for the clipboard, **New chat from here** to start a branch, or **Copy to chat** to reuse context. Pin an individual message with the pin that appears on hover. **Settings → Use project memory** includes recent and relevant saved decisions by default. Other projects stay separate unless you explicitly attach their content. Changing a decision keeps a signed history. The previous version drops out of automatic recall.

## Recover drafts

Drafts save to this device as you type. Unsent text is separate from signed work. Before creating a vault, draft protection depends on access to your operating system account. A temporary encryption key lives beside setup drafts. Creating your vault re-encrypts them with keys derived from the vault key. The Drafts directory also stores attachments, session state and pending timestamp requests. It sits beside Vault.origon and is separate from vault backups. Use one running copy per vault.

## Text size and Markdown

Adjust text size in Settings or with Cmd/Ctrl and +, − or 0. Replies support headings, emphasis, lists, tables, quotes and code. The copy button on code copies the original code. Links copy their address. The renderer makes no network requests for embedded content.

## Open a project

1. Choose **Open project** or Cmd/Ctrl+O. Click the folder name in the sidebar for **Editor**, **Project brain**, **Memory**, **Switch project** or **Close project**. Open Editor to browse project files.
2. Open files in tabs. Cmd/Ctrl+S saves the file and signs a snapshot. Creating a file in the editor also signs it. If writing succeeds and signing fails, Origon tells you to save again. Changes by other tools or agents are only covered once you save the file in Origon. Use Preview Markdown for a rendered document. Closing a dirty tab needs confirmation. Save before quitting. Unsaved editor buffers live in memory. If another tool changes the file, copy your draft before reopening it. Saving replaces a file and may change filesystem metadata.
3. **Add to chat** uses the selected text or the current file if no text is selected. Choose **+ → Context** to adjust the reference budget or include related files. Check **Review input** before you send.

## Explore project files

1. Select the folder name and choose **Project brain**.
2. Choose **Sources** to find a document. Select a linked node to refocus the map or the center to edit.
3. Choose **Tasks** to see Markdown checkboxes. Select a task to jump to its source.
4. Select the download icon to save a Markdown index in the project root.

The map follows relative Markdown links, wiki links such as `[[notes/Protocol|Method]]` and some imports. Drag or zoom to explore. Files without connections show a project overview.

The index is rebuilt when you open a folder and checked for changes approximately every 15 seconds. It skips symbolic links, hidden paths, common build/vendor directories, unsupported formats and some conventional secret filenames. It is limited to 6,000 readable files, 48 MiB total, 1 MiB per file, 60,000 visited entries and 20 directory levels. It does not enforce every .gitignore rule. Open only trusted projects. The whole index stays local. Review suggested excerpts for secrets. A local agent may read additional files under its own permissions.

## Use project memory

1. Select the folder name and choose **Memory**. You can also pin a reply in a chat.
2. Save a decision with a topic. Updating it keeps the earlier signed version in history.
3. Search your notes or add one to a chat. Check **Review input** to see which excerpts the agent will receive.

**Settings → Use project memory** controls automatic recall. Each project uses its own folder path. If you rename or move a folder, look in **Vault** for the previous records.

## Git and version history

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

## Connect an agent

- **My subscription** launches an installed CLI. Configure Codex, Claude Code, Antigravity, Gemini CLI or OpenCode separately in a terminal. Open Settings to see detected executables. Origon sends the signed prompt on standard input and captures returned text. The CLI determines account eligibility, paid API settings, project trust, tools and usage. Review requests read-oriented permissions where supported. Agent defaults can allow edits and commands. Antigravity uses its native permissions. Stop requests cancellation without rolling back edits or provider charges.
- **API key or local model** uses direct APIs or local Ollama. Check the model ID against your account. Keys are held for the unlocked session. API billing is separate from consumer subscriptions.
- **Origon credits** uses a separately configured pilot gateway. Ask your pilot administrator for its origin and token. There is no automatic fallback between accounts. Demo mode simulates usage and returns a test response. No live subscription, payment processor or managed production gateway is included.

Each request is signed before dispatch. Confirm the destination, account and selected input. After dispatch, a failed request remains in the vault. A retry may incur provider charges. A duplicate gateway request is refused, including when its previous result was lost. Check the ledger first. Use **… → New chat from here** to continue with a different provider.

In Review mode, you can opt into sending follow-ups without confirming each one for that chat. This permission is tied to the agent, executable, folder and history limit. Revoke it in **… → Chat context**, lock the vault or quit. Retries, Agent defaults, direct APIs and Origon credits always ask for confirmation.

The context budget limits appended reference characters, excluding the new request, signature footer and anything the agent independently reads. Small, Balanced and Extended allow approximately 4,000, 12,000 and 30,000 characters. Earlier history uses query matches, deterministic excerpts and a binary tree. Explicit references get priority. The input preview shows the text included under the limit. Recent turns receive more room. Excerpts can omit critical details. Reopen the original before relying on them.

## Protect your vault

Use **Tools → Vault** to search across projects or import a chat.

Your first signature creates a password-protected local vault. Use a long unique passphrase. The signing key cannot be recovered without the password. Back up the encrypted vault from Settings. Restore into an empty vault location. The desktop app reads the previous Origon vault format. Do not edit the same vault in two running copies.

- macOS uses `~/Library/Application Support/Origon-Local/Vault.origon`.
- Linux uses `$XDG_DATA_HOME/origon/Vault.origon` or `~/.local/share/origon/Vault.origon`.
- Windows uses `%LOCALAPPDATA%\Origon\Vault.origon`.

The app uses Ed25519, SHA-256 and AES-256-GCM with PBKDF2-HMAC-SHA256 at 600,000 iterations. It locks after about 15 minutes of inactivity. Editor drafts are kept in memory behind the lock. Files in your project are ordinary unencrypted files. Locking does not erase clipboard history or external copies.

## Sign without AI

Select **Tools → Sign work**. Paste text or attach files. Select **Sign and save** to save a local record.

**Sign work** signs text, code or multiple file descriptors without calling a model. Attached files contribute their names, byte counts and hashes. Keep the originals. Save and sign in the editor also records the text. **Prompt** adds a visible OG1 identifier, destination, usage notice, public key and signature. Anyone can strip or copy this marker. It is not a statistical watermark. A provider may retain submitted material according to its own terms and settings.

## Export a receipt

1. Open your chat and click **Signed**. For other records, open **Export**.
2. Check the timestamp status if you need an independent date.
3. Choose **Signed receipt** in a chat or **Receipt · no content** in another record.
4. Save the file. Keep the original signed record in your vault.

Use a receipt to disclose a signed hash, key, record identifier, event count, device time and optional timestamp without the underlying text. Signed JSON includes the full content and permits independent verification. HTML is a readable copy.

## Verify a record

1. Open **Tools → Verify**.
2. Select **Open signed JSON or receipt**. For a signed prompt, paste it with its original footer and choose **Verify prompt**.
3. Check the result and compare the public key through a trusted channel.

You can also use the included Node verifier. A self-declared name is not identity verification. The signature attests to the signed bytes under that key. It does not establish originality, grant a patent, bind a provider, prevent training or prove that a model generated a particular answer.

## Check timestamps

Open your chat and choose **Signed**. A FreeTSA date means the last event has an independent timestamp. If the request is pending, keep Origon open and the vault unlocked.

**Settings → Automatic timestamps** is on by default for newly signed events. Origon sends each signed event’s hash to [FreeTSA](https://freetsa.org/) in the background. The service sees your IP address. Message and file contents stay out of this request. Origon verifies the [RFC 3161](https://www.rfc-editor.org/rfc/rfc3161.html) response. During an outage the local signature remains valid and Origon retries pending events while open and unlocked. The timestamp records when the service received the hash. It can be later than the time on your device. To include it on a receipt, check the latest event in **Signed** before exporting. Turning automatic timestamps off clears pending requests and leaves local signing on. Previously saved records are never submitted in bulk.

## Monitor public sources

**Monitor** fetches up to five readable articles each from OpenAI News and Anthropic Research. Matching is local across signed text in the vault. **Compare** accepts pasted material, plain text or selectable PDF text. Linux and Windows need Poppler's pdftotext on PATH for PDFs. Seven-word matches and visible OG1 identifiers are leads. Short, translated or paraphrased passages may be missed. Common phrases and copied identifiers can cause false positives. Reports can contain sensitive excerpts.

The optional [The Stack v3 lookup](https://huggingface.co/spaces/HuggingFaceCode/in-the-stack) sends the supplied GitHub handle to Hugging Face. Dataset inclusion says nothing definitive about any particular model. Weekly checks run when Origon is open and unlocked. The enabled setting, handle and last run time are stored in local preferences alongside the vault. Turn off weekly checks to clear the saved handle. Reports stay in the encrypted vault.

Public feeds and third-party tools can change. This build has no access to providers' private training data, no continuous web crawler and no independent Origon countersignature service.

## Desktop requirements

On Apple Silicon, open Origon.app. On Windows x64, extract the entire folder and run Origon.exe. On Linux x64, extract the archive and run `./origon` from its folder. Linux needs GTK 3, EGL, OpenGL ES 2 and working graphics drivers. On Ubuntu, the runtime libraries include libgtk-3-0, libegl1, libgles2 and libgl1-mesa-dri. Windows may need the Microsoft Visual C++ x64 runtime. These are development builds. The Mac version is ad-hoc signed, without Apple notarization. Windows has no publisher signature.
