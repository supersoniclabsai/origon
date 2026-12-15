part of 'main.dart';

extension ContextUI on _DeskState {
  void addExcerpt(String? id, String label, String value) {
    final attached = attachments(id);
    var unique = label;
    for (
      int i = 2;
      attached.containsKey(unique) && attached[unique] != value;
      i++
    ) {
      unique = '$label ($i)';
    }
    attached[unique] = value;
    persistContext(id);
    if (id != null) approved.remove(id);
    redraw();
  }

  Future<Signed?> chooseContext(String title, Iterable<Signed> options) async {
    final all = options.toList();
    var search = '';
    return showDialog<Signed>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (_, update) {
          final matches = all
              .where(
                (r) =>
                    search.isEmpty ||
                    r.title.toLowerCase().contains(search) ||
                    projectName(r).toLowerCase().contains(search) ||
                    r.rows.any(
                      (row) => stripContext(
                        row['text'],
                      ).toLowerCase().contains(search),
                    ),
              )
              .toList();
          return AlertDialog(
            title: horizontal([
              Expanded(child: txt(title, size: 18, weight: FontWeight.w600)),
              iconButton('Close', K.close, () => Navigator.pop(ctx)),
            ]),
            content: SizedBox(
              width: 460,
              height: 340,
              child: Column(
                children: [
                  TextField(
                    autofocus: true,
                    onChanged: (v) =>
                        update(() => search = v.trim().toLowerCase()),
                    decoration: const InputDecoration(
                      hintText: 'Search chats and memories',
                      prefixIcon: Icon(K.search, size: 17),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: matches.isEmpty
                        ? Center(child: hint('No matches'))
                        : ListView.builder(
                            itemCount: matches.length,
                            itemBuilder: (_, i) {
                              final r = matches[i];
                              return linkRow(
                                lineOf(r.title, 56),
                                [
                                  if (projectName(r).isNotEmpty) projectName(r),
                                  if (r.chat) r.first['provider'] else 'Memory',
                                  pretty(r.first['date']),
                                ].join(' · '),
                                r.chat ? K.chat_outlined : K.pin,
                                () => Navigator.pop(ctx, r),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> bringContext(String? id) async {
    final retired = vault.entries
        .map((r) => contextOf(r.first)['supersedes'])
        .whereType<String>()
        .toSet();
    final selected = await chooseContext(
      'Add context',
      vault.entries.where(
        (r) =>
            r.id != id &&
            (r.chat ||
                r.first['license'] == 'Project memory' &&
                    !retired.contains(r.hash)),
      ),
    );
    if (selected == null || locked) return;
    addExcerpt(
      id,
      selected.title,
      selected.chat ? compactHistory(selected.rows) : selected.first['text'],
    );
  }

  Future<void> transfer(
    String title,
    String text, {
    String? from,
    bool move = false,
  }) async {
    final dest = await chooseContext(
      move ? 'Move to chat' : 'Copy to chat',
      vault.entries.where((r) => r.id != from && r.chat),
    );
    if (dest == null || locked) return;
    final target = attachments(dest.id);
    var unique = title;
    for (int i = 2; target.containsKey(unique) && target[unique] != text; i++) {
      unique = '$title ($i)';
    }
    // Commit the destination first. A failed move leaves the source intact.
    final next = {...target, unique: text};
    book.put('context:${slotFor(dest.id)}', next);
    target[unique] = text;
    approved.remove(dest.id);
    if (move) {
      attachments(from).remove(title);
      persistContext(from);
    }
    nav('Record', record: dest);
    chatFocus.requestFocus();
  }

  Future<void> inspectExcerpt(String? id, String name, String value) async {
    final others = vault.entries.any((r) => r.chat && r.id != id);
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: horizontal([
          Expanded(child: txt(name, max: 1, weight: FontWeight.w600)),
          iconButton('Close', K.close, () => Navigator.pop(ctx)),
        ]),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(child: SelectableText(value)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'copy'),
            child: const Text('Copy'),
          ),
          if (directory.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'save'),
              child: const Text('Save to memory'),
            ),
          if (others)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'duplicate'),
              child: const Text('Copy to chat'),
            ),
          if (others)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'move'),
              child: const Text('Move to chat'),
            ),
        ],
      ),
    );
    if (locked) return;
    switch (choice) {
      case 'move':
      case 'duplicate':
        await transfer(name, value, from: id, move: choice == 'move');
      case 'copy':
        await copy(value);
      case 'save':
        await remember(text: value, key: name);
    }
  }

  Widget attachedItems(String? id, bool dock) {
    final items = attachments(id);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: dock ? 68 : 100),
      child: SingleChildScrollView(
        child: flow([
          for (final e in items.entries)
            InputChip(
              label: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: dock ? 142 : 280),
                child: txt(e.key, size: 12, max: 1),
              ),
              onPressed: () => guard(() => inspectExcerpt(id, e.key, e.value)),
              onDeleted: () {
                items.remove(e.key);
                persistContext(id);
                redraw();
              },
            ),
          if (id == null && autoContext)
            InputChip(
              label: const Text('Related files'),
              onDeleted: () {
                autoContext = false;
                redraw();
              },
            ),
        ]),
      ),
    );
  }
}
