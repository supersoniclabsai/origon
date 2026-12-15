part of 'main.dart';

extension ProjectProofUI on _DeskState {
  Future<bool> autoVersion(String root, String trigger, Signed event) async {
    final token = vault.generation;
    try {
      await projectLog.capture(root, trigger: trigger, source: event);
      if (mounted && token == vault.generation) {
        if (failedScope == scope(root)) {
          failedScope = null;
          projectIssue = null;
        }
        redraw();
      }
      return true;
    } catch (e) {
      if (mounted && token == vault.generation) {
        failedScope = scope(root);
        projectIssue = error(e);
        toast(
          '${path.basename(root)} · Project snapshot failed. $projectIssue',
        );
        redraw();
      }
      return false;
    }
  }

  Future<void> signProject() async {
    final root = directory;
    final note = TextEditingController();
    final ok = await dialog(
      'Sign ${path.basename(root)}',
      vertical([
        txt(
          'This signs supported files saved on disk. Hidden paths, dependencies, build folders and common secret names are excluded.',
        ),
        if (tabs.values.any((t) => t.dirty))
          txt('Unsaved edits are excluded.', color: blue),
        field(
          note,
          'My contribution (optional)',
          lines: 4,
          placeholder: 'What did you decide, change or test?',
        ),
        hint(
          'Your statement stays in the vault unless you choose to include it in a certificate.',
        ),
      ]),
      ok: 'Sign version',
      validate: () =>
          note.text.length > 3000 ? 'Use up to 3,000 characters.' : null,
    );
    final text = note.text;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      note.dispose();
    });
    if (!ok || root != directory || !await ensure() || directory != root)
      return;
    busy = 'Signing saved files';
    redraw();
    try {
      final version = await projectLog.capture(root, decision: text);
      if (!mounted || locked || directory != root) return;
      selectedVersion = null;
      projectIssue = null;
      failedScope = null;
      if (version == null)
        toast(
          'The latest version already matches these files and Git revision.',
        );
    } finally {
      busy = null;
      redraw();
    }
  }

  Future<void> shareVersion(ProjectVersion version, {int? selected}) async {
    var mode = selected == null ? Disclosure.summary : Disclosure.file;
    var include = false;
    int? index = selected;
    final ok = await dialog(
      'Export certificate',
      StatefulBuilder(
        builder: (ctx, update) => vertical([
          label('${version.title} · Version ${version.number}'),
          hint(
            'Includes the signing name, public key, project name, linked version history, Git IDs and available timestamps. File contents and chats stay private.',
          ),
          DropdownButtonFormField<Disclosure>(
            initialValue: mode,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'File details'),
            items: [
              for (final m in Disclosure.values)
                DropdownMenuItem(value: m, child: txt(m.label)),
            ],
            onChanged: (v) {
              if (v != null) update(() => mode = v);
            },
          ),
          if (mode == Disclosure.file)
            linkRow(
              index == null ? 'Choose one file' : version.files[index!]['name'],
              'Include this path and fingerprint',
              K.description_outlined,
              () async {
                final i = await chooseFile(version.files);
                if (i != null && ctx.mounted) update(() => index = i);
              },
            ),
          if (mode == Disclosure.all)
            txt(
              'All ${version.count} relative paths, sizes and fingerprints will be visible.',
              color: blue,
              size: 13,
            ),
          if (version.statement != null)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: label('Include my contribution'),
              subtitle: txt(
                version.statement!['text'],
                size: 13,
                max: include ? null : 3,
                color: soft,
              ),
              value: include,
              onChanged: (v) => update(() => include = v == true),
            ),
          if (version.stamped == null)
            hint(
              'This version has no verified timestamp yet. Export again after it arrives to include it.',
            ),
        ]),
      ),
      ok: 'Export',
      validate: () => mode == Disclosure.file && index == null
          ? 'Choose a file to include.'
          : null,
    );
    if (!ok || !mounted || locked) return;
    final data = exportProject(
      vault,
      version,
      mode,
      index: index ?? 0,
      includeNote: include,
    );
    final output = utf8.encode(jsonEncode(data));
    demand(
      output.length < 64000000,
      'The certificate exceeds the 64 MB verifier limit.',
    );
    if (await saveAs(
      'Origon-v${version.number}-${version.event.substring(0, 10)}.origon.json',
      output,
      vault.file,
    )) {
      toast('Certificate exported.');
    }
  }

  Future<int?> chooseFile(List<Obj> files) async {
    var search = '';
    return showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: label('Choose one file'),
        content: SizedBox(
          width: 470,
          height: 420,
          child: StatefulBuilder(
            builder: (_, update) {
              final items = files.indexed
                  .where((f) => f.$2['name'].toLowerCase().contains(search))
                  .toList();
              return Column(
                children: [
                  TextField(
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: 'Search signed files',
                      prefixIcon: Icon(K.search),
                    ),
                    onChanged: (s) => update(() => search = s.toLowerCase()),
                  ),
                  const SizedBox(height: 14),
                  if (items.isEmpty) hint('No matching files.'),
                  Expanded(
                    child: ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final (index, f) = items[i];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: txt(f['name']),
                          leading: const Icon(
                            K.insert_drive_file_outlined,
                            size: 18,
                          ),
                          onTap: () => Navigator.pop(ctx, index),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Future<void> compareFolder(List<Obj> files, {String? root}) async {
    final dir = root ?? await folder();
    if (dir == null || locked || !mounted) return;
    final token = vault.generation;
    busy = 'Comparing saved files';
    redraw();
    late FileDelta diff;
    try {
      final current = await scanProject(
        Directory(dir).resolveSymbolicLinksSync(),
      );
      vault.check(token);
      diff = FileDelta(files, current);
    } finally {
      busy = null;
      redraw();
    }
    if (!mounted || locked) return;
    await dialog(
      diff.changes == 0 ? 'All covered files match' : 'Folder differs',
      vertical([
        txt(
          diff.changes == 0
              ? '${diff.total} files match by path and SHA-256.'
              : diff.summary,
        ),
        for (final group in [
          ('Changed', diff.modified),
          ('Added', diff.added),
          ('Removed', diff.removed),
        ])
          if (group.$2.isNotEmpty) ...[
            label(group.$1),
            SelectableText(group.$2.take(40).join('\n')),
            if (group.$2.length > 40) hint('And ${group.$2.length - 40} more'),
          ],
        hint('Only supported files on disk were compared.'),
      ]),
      ok: 'Done',
      cancel: false,
    );
  }

  Future<void> identifyFile(List<Obj> files) async {
    final name = (await pickFiles()).firstOrNull;
    if (name == null || !mounted || locked) return;
    final generation = vault.generation;
    final result = await findFingerprint(name, files);
    if (!mounted || locked || vault.generation != generation) return;
    final match = result.match;
    await dialog(
      result.exact
          ? 'Exact file match'
          : match == null
          ? 'No match found'
          : 'Visual resemblance only',
      vertical([
        txt(path.basename(name)),
        if (match != null) ...[
          label(match['name']),
          if (result.exact)
            SelectableText(
              match['digest'],
              style: const TextStyle(fontFamily: 'Lilex', fontSize: 12),
            ),
        ],
        hint(
          result.exact
              ? 'The SHA-256 fingerprint matches, even if the file was renamed.'
              : match != null
              ? 'The bytes differ. Similar image patterns can occur by chance. Review both images.'
              : 'No disclosed fingerprint matched. Visual comparisons are limited to supported images.',
        ),
      ]),
      cancel: false,
      ok: 'Done',
    );
  }

  Future<void> detailsFor(ProjectVersion v) async {
    final pending = timeQueue.containsKey(v.event);
    final allowStamp = v.stamped == null && !pending && page == 'Signatures';
    if (await dialog(
          'Signature details',
          vertical([
            label('Signed by ${v.record.first['owner']}'),
            hint(
              'Signing names are self-declared. Check the public key with the signer separately.',
            ),
            for (final entry in [
              ('Ed25519 public key', v.record.pub),
              ('Project fingerprint', v.root),
              ('Signed event', v.event),
              ('Previous version', v.info['previous'] as String),
              ('Linked event', v.record.first['responseID'] as String),
              ('Git revision', v.info['commit'] as String),
              ('Device time', v.record.first['date'] as String),
              (
                'FreeTSA',
                v.stamped ?? (pending ? 'Pending' : 'No verified timestamp'),
              ),
            ])
              if (entry.$2.isNotEmpty)
                vertical([
                  label(entry.$1),
                  SelectableText(
                    entry.$2,
                    style: const TextStyle(
                      fontFamily: 'Lilex',
                      fontSize: 12.5,
                      color: soft,
                    ),
                  ),
                ], gap: 4),
            if (allowStamp)
              hint(
                'FreeTSA receives the signed event hash and your IP address.',
              ),
          ]),
          ok: allowStamp ? 'Add timestamp' : 'Done',
          cancel: allowStamp,
        ) &&
        allowStamp &&
        !locked) {
      await stampRecord(v.record);
    }
  }

  Widget signaturePanel(
    ProjectVersion v, {
    String? note,
    required List<Widget> actions,
  }) {
    final pending = page == 'Signatures' && timeQueue.containsKey(v.event);
    final date = pretty(v.stamped ?? v.record.first['date']);
    final time = v.stamped != null
        ? 'FreeTSA · $date'
        : pending
        ? 'Timestamp pending · $date local'
        : 'Device time · $date';
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff302c42), Color(0xff26262f), Color(0xff25262b)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xff433c59)),
      ),
      child: vertical([
        horizontal([
          RepaintBoundary(
            child: CustomPaint(
              size: Size.square(narrow ? 88 : 118),
              painter: Mark(v.root),
            ),
          ),
          Expanded(
            child: vertical([
              txt(
                '${v.title} · v${v.number}',
                size: 20,
                weight: FontWeight.w700,
              ),
              horizontal([
                const Icon(K.verified_outlined, color: green, size: 16),
                Expanded(
                  child: txt(
                    page == 'Proof'
                        ? 'Signature valid · ${v.count} ${v.count == 1 ? 'file' : 'files'}'
                        : 'Signed by ${v.record.first['owner']} · ${v.count} ${v.count == 1 ? 'file' : 'files'}',
                    size: 13,
                  ),
                ),
              ], gap: 6),
              txt(time, size: 12.5, color: v.stamped != null ? green : soft),
            ], gap: 6),
          ),
          iconButton(
            'Signature details',
            K.fingerprint,
            () => guard(() => detailsFor(v)),
          ),
        ], gap: 18),
        if (note != null) ...[
          const Divider(height: 1),
          vertical([
            txt(
              'Signer statement',
              size: 12,
              color: blue,
              weight: FontWeight.w600,
            ),
            SelectableText(note),
          ], gap: 5),
        ],
        Wrap(spacing: 10, runSpacing: 8, children: actions),
      ], gap: 18),
    );
  }

  Future<void> compareKey(ProjectVersion version) async {
    String typed = '';
    await dialog(
      'Compare signing key',
      StatefulBuilder(
        builder: (_, update) {
          final matches = typed == version.record.pub;
          return vertical([
            hint(
              'Get the public key from the signer through a separate trusted channel.',
            ),
            TextField(
              autofocus: true,
              maxLines: 2,
              onChanged: (v) => update(() => typed = v.trim()),
              decoration: const InputDecoration(
                labelText: 'Expected Ed25519 public key',
              ),
            ),
            if (typed.isNotEmpty)
              txt(
                matches ? 'Signing key matches' : 'Different signing key',
                color: matches ? green : const Color(0xffffac96),
                weight: FontWeight.w600,
              ),
          ]);
        },
      ),
      cancel: false,
      ok: 'Done',
    );
  }

  Widget proofView(ProjectProof proof) {
    final version = proof.version;
    return vertical([
      horizontal([
        iconButton('Back to Verify', K.arrow_back, () => nav('Verify')),
        Expanded(child: heading('Project certificate')),
      ]),
      signaturePanel(
        version,
        note: proof.note,
        actions: [
          if (proof.files.isNotEmpty)
            action(
              'Check file',
              K.search,
              () => guard(() => identifyFile(proof.files)),
              primary: true,
            ),
          if (proof.mode == Disclosure.all)
            action(
              'Compare folder',
              K.folder_open,
              () => guard(() => compareFolder(proof.files)),
            ),
          action(
            'Compare key',
            K.person_outline,
            () => guard(() => compareKey(version)),
          ),
        ],
      ),
      label('Signing name · ${version.record.first['owner']}'),
      hint(
        '${proof.history.length} linked ${proof.history.length == 1 ? 'version' : 'versions'} · ${proof.history.where((v) => v.stamped != null).length} with verified timestamps',
      ),
      hint(
        'Check the key with the signer. A valid signature does not establish identity or ownership.',
      ),
      if (proof.mode == Disclosure.summary)
        hint(
          'This certificate contains no file list. Ask the signer for a file proof to check a copy.',
        )
      else ...[
        label(
          proof.mode == Disclosure.file
              ? 'Verified file inclusion'
              : 'Verified file list',
        ),
        for (final item in proof.files.take(12))
          txt(item['name'], size: 13, mono: true),
        if (proof.files.length > 12)
          hint('And ${proof.files.length - 12} more'),
      ],
    ]);
  }

  Widget signatureHistory() {
    final key = viewing?.privateIndex?['scope'] ?? scope(directory);
    final current = directory.isNotEmpty && key == scope(directory);
    final history = [
      for (final item in vault.entries)
        if (isVersion(item) && item.privateIndex?['scope'] == key)
          ProjectVersion(item),
    ]..sort((a, b) => b.number.compareTo(a.number));
    final selected =
        history.where((v) => v.event == selectedVersion).firstOrNull ??
        history.firstOrNull;
    final archived = viewing != null;
    final sourceId = selected?.record.first['responseID'];
    final linked = sourceId == null || sourceId == ''
        ? null
        : vault.entries
              .where((e) => e.events.any((row) => row['hash'] == sourceId))
              .firstOrNull;
    final failure = failedScope == key ? projectIssue : null;
    final name = selected?.title ?? path.basename(directory);
    return vertical([
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 12,
        spacing: 14,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (archived)
                iconButton('Back to vault', K.arrow_back, () => nav('Vault')),
              txt('Project signatures', size: 19, weight: FontWeight.w700),
            ],
          ),
          if (current && selected != null)
            action('Sign version', K.pen, () => guard(signProject)),
        ],
      ),
      if (failure != null)
        txt('Latest snapshot failed. $failure', color: const Color(0xffffba8d)),
      if (selected == null) ...[
        const SizedBox(height: 32),
        Center(
          child: RepaintBoundary(
            child: CustomPaint(
              size: const Size.square(124),
              painter: Mark(digest(name)),
            ),
          ),
        ),
        Center(child: txt(name, size: 22, weight: FontWeight.w700)),
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 420),
            child: Text(
              'Sign a snapshot of the saved files. Origon adds versions after editor saves and agent edits when files or the Git revision change.',
              textAlign: TextAlign.center,
              style: TextStyle(color: soft, height: 1.5),
            ),
          ),
        ),
        Center(
          child: action(
            'Sign project',
            K.fingerprint,
            () => guard(signProject),
            primary: true,
          ),
        ),
      ] else ...[
        signaturePanel(
          selected,
          note: selected.statement?['text'],
          actions: [
            action(
              'Export certificate',
              K.ios_share_outlined,
              () => guard(() => shareVersion(selected)),
              primary: true,
            ),
            action(
              'Check file',
              K.search,
              () => guard(() async {
                selected.validateIndex();
                await identifyFile(selected.files);
              }),
            ),
            action(
              'Compare folder',
              K.folder_open,
              () => guard(() async {
                selected.validateIndex();
                await compareFolder(
                  selected.files,
                  root: current ? directory : null,
                );
              }),
            ),
          ],
        ),
        if (linked != null)
          linkRow(
            linked.chat ? 'Open linked chat' : 'Open signed file',
            linked.title,
            linked.chat ? K.chat_outlined : K.description_outlined,
            () => nav('Record', record: linked),
          ),
        heading(
          'Version history',
          TextButton.icon(
            onPressed: () => guard(() async {
              final i = await chooseFile(selected.files);
              if (i != null && !locked)
                await shareVersion(selected, selected: i);
            }),
            icon: const Icon(K.insert_drive_file_outlined, size: 15),
            label: const Text('Prove one file'),
          ),
        ),
        for (final (i, v) in history.indexed.take(versionLimit))
          versionRow(
            v,
            i + 1 < history.length ? history[i + 1] : null,
            selected.event == v.event,
          ),
        if (history.length > versionLimit)
          TextButton(
            onPressed: () {
              versionLimit += 40;
              redraw();
            },
            child: const Text('Show older versions'),
          ),
      ],
    ], gap: 12);
  }

  Widget versionRow(ProjectVersion v, ProjectVersion? prior, bool active) {
    final commit = v.info['commit'] as String;
    final detail = prior == null
        ? '${v.count} initial ${v.count == 1 ? 'file' : 'files'}'
        : FileDelta(prior.files, v.files).summary;
    return Semantics(
      selected: active,
      child: Material(
        borderRadius: BorderRadius.circular(10),
        color: active ? tint : Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            selectedVersion = v.event;
            redraw();
            if (mainScroll.hasClients)
              mainScroll.animateTo(
                0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
              );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: horizontal([
              SizedBox(
                width: 42,
                child: txt(
                  'v${v.number}',
                  color: active ? blue : soft,
                  mono: true,
                  weight: FontWeight.w600,
                ),
              ),
              Icon(
                v.statement != null
                    ? K.person_outline
                    : v.info['trigger'] == 'editor'
                    ? K.ide
                    : v.info['trigger'] == 'agent'
                    ? K.terminal
                    : K.fingerprint,
                size: 18,
                color: active ? blue : soft,
              ),
              Expanded(
                child: vertical([
                  txt(
                    v.statement == null
                        ? v.trigger
                        : active
                        ? 'Contribution recorded'
                        : v.statement!['text'],
                    max: 1,
                    weight: FontWeight.w500,
                  ),
                  txt(
                    [
                      detail,
                      if (commit.isNotEmpty) commit.substring(0, 8),
                      if (narrow) pretty(v.record.first['date']),
                    ].join(' · '),
                    color: soft,
                    size: 12,
                  ),
                ], gap: 4),
              ),
              if (!narrow)
                txt(pretty(v.record.first['date']), size: 12, color: soft),
              if (v.stamped != null)
                const Tooltip(
                  message: 'Timestamp verified',
                  child: Icon(K.verified_outlined, color: green, size: 16),
                ),
              Icon(
                active ? K.check : K.chevron_right,
                color: active ? blue : soft,
                size: 16,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
