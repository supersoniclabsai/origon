part of 'main.dart';

extension Shell on _DeskState {
  Widget sideLink(
    String name,
    IconData icon,
    VoidCallback? onTap,
    bool selected, {
    String? sub,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Semantics(
        selected: selected,
        child: Material(
          color: selected ? raised : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: horizontal([
                Icon(icon, size: 17, color: color ?? (selected ? ink : soft)),
                Expanded(
                  child: vertical([
                    txt(
                      name,
                      color: ink,
                      size: 14,
                      max: 1,
                      weight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                    if (sub != null) txt(sub, size: 12, max: 1, color: soft),
                  ], gap: 0),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget sidebarButton(
    String title,
    IconData icon,
    VoidCallback callback, {
    Widget? end,
  }) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: callback,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: horizontal([
            Icon(icon, size: 17, color: ink),
            Expanded(child: txt(title, weight: FontWeight.w500, max: 1)),
            ?end,
          ]),
        ),
      ),
    );
  }

  Widget projectMenu() {
    if (directory.isEmpty)
      return sidebarButton(
        'Open project',
        K.folder_open,
        () => guard(pickProject),
      );
    return menu(
      'Project menu',
      [
        option('Editor', K.ide),
        option('Project brain', K.brain),
        option('Memory', K.layers_outlined),
        option('Project signatures', K.fingerprint),
        const PopupMenuDivider(),
        option('Switch project', K.folder_open),
        option('Close project', K.close),
      ],
      (v) {
        if (v == 'Close project') {
          guard(() => openProject(''));
          return;
        }
        if (v == 'Switch project') {
          guard(pickProject);
          return;
        }
        nav(
          {
            'Editor': 'Project',
            'Project brain': 'Brain',
            'Memory': 'Memory',
            'Project signatures': 'Signatures',
          }[v]!,
        );
      },
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: horizontal([
          const Icon(K.folder_outlined, size: 17, color: blue),
          Expanded(
            child: txt(
              path.basename(directory),
              weight: FontWeight.w500,
              max: 1,
            ),
          ),
          const Icon(K.expand_more, size: 15, color: soft),
        ]),
      ),
    );
  }

  Widget toolsMenu() => menu(
    'More tools',
    [
      option('Sign work', K.fingerprint),
      option('Vault', K.inventory_2_outlined),
      option('Verify', K.verified_outlined),
      option('Monitor', K.radar),
      if (!chat) ...[const PopupMenuDivider(), option('Guide', K.book)],
    ],
    (v) {
      if (v == 'Guide') {
        guard(openGuide);
        return;
      }
      nav(v == 'Sign work' ? 'Sign' : v);
    },
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: horizontal([
        const Icon(K.more, size: 17, color: soft),
        Expanded(child: txt('Tools', size: 14, max: 1)),
      ]),
    ),
  );

  Widget side() {
    final hasProject = directory.isNotEmpty;
    final current = scope(directory);
    final recent = vault.entries
        .where(
          (r) =>
              r.chat && (!hasProject || contextOf(r.first)['scope'] == current),
        )
        .toList();
    final filesView = hasProject && page == 'Project';
    return ColoredBox(
      color: const Color(0xff252629),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: Platform.isMacOS ? 48 : 44,
              child: Align(
                alignment: Alignment.centerRight,
                child: iconButton('Hide sidebar', K.panel, toggleSidebar),
              ),
            ),
            sidebarButton(
              'New chat',
              K.pen,
              () => nav('Workspace'),
              end: txt(
                Platform.isMacOS ? '⌘N' : 'Ctrl N',
                size: 11,
                color: soft,
              ),
            ),
            projectMenu(),
            const SizedBox(height: 16),
            if (filesView)
              Expanded(child: explorer())
            else if (recent.isEmpty)
              const Spacer()
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 3, 8, 8),
                child: txt(
                  'Chats',
                  size: 12,
                  weight: FontWeight.w600,
                  color: soft,
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: recent.length,
                  itemBuilder: (_, i) {
                    final r = recent[i], selected = viewing?.id == r.id;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 1),
                      child: Semantics(
                        selected: selected,
                        child: Material(
                          color: selected
                              ? const Color(0xff36373c)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            onTap: () => nav('Record', record: r),
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 8,
                              ),
                              child: horizontal([
                                Expanded(
                                  child: txt(
                                    r.title,
                                    max: 1,
                                    size: 14,
                                    color: selected
                                        ? ink
                                        : const Color(0xffd1d1d6),
                                  ),
                                ),
                                if (jobs.containsKey(r.id))
                                  const SizedBox.square(
                                    dimension: 12,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.5,
                                      color: blue,
                                    ),
                                  ),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 8),
            horizontal([
              Expanded(child: toolsMenu()),
              if (vault.unlocked)
                iconButton('Lock vault', K.lock_outline, lock),
              iconButton(
                'Settings',
                K.settings_outlined,
                () => nav('Settings'),
              ),
            ], gap: 3),
          ],
        ),
      ),
    );
  }

  void toggleSidebar() {
    sideOpen = !sideOpen;
    redraw();
  }

  Widget shell() {
    final full = page == 'Record' && !external && viewing?.chat == true;
    final showChat = chat || full;
    final width = MediaQuery.sizeOf(context).width;
    final widthSide = math.min(sideSize, math.max(194.0, width - 585));
    final standalone = page == 'Project'
        ? studio()
        : SingleChildScrollView(
            controller: mainScroll,
            padding: EdgeInsets.all(narrow ? 18 : 30),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 950),
                child: switch (page) {
                  'Sign' => compose(),
                  'Brain' => projectBrain(),
                  'Memory' => memory(),
                  'Vault' => archive(),
                  'Verify' => verifyView(),
                  'Signatures' => signatureHistory(),
                  'Proof' => proofView(publicProof!),
                  'Record' when !full => recordView(viewing!),
                  'Monitor' => monitor(),
                  'Settings' => settings(),
                  _ => const SizedBox.shrink(),
                },
              ),
            ),
          );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sideOpen) ...[
          SizedBox(width: widthSide, child: side()),
          MouseRegion(
            cursor: SystemMouseCursors.resizeColumn,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragUpdate: (d) {
                sideSize = (widthSide + d.delta.dx).clamp(
                  194,
                  math.min(355, math.max(194.0, width - 585)),
                );
                redraw();
              },
              child: Container(width: 4, color: const Color(0xff252629)),
            ),
          ),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showChat || !sideOpen)
                SizedBox(
                  height: 54,
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: !sideOpen && Platform.isMacOS ? 88 : 16,
                      right: 18,
                      top: 4,
                    ),
                    child: horizontal([
                      if (!sideOpen)
                        iconButton('Show sidebar', K.panel, toggleSidebar),
                      if (!sideOpen)
                        iconButton('New chat', K.pen, () => nav('Workspace')),
                      Expanded(
                        child:
                            full &&
                                (!sideOpen ||
                                    (directory.isNotEmpty &&
                                        contextOf(viewing!.first)['scope'] !=
                                            scope(directory)))
                            ? txt(
                                viewing!.title,
                                max: 1,
                                weight: FontWeight.w600,
                              )
                            : const SizedBox.shrink(),
                      ),
                      if (chat)
                        Tooltip(
                          message: 'Origon guide · F1',
                          child: TextButton.icon(
                            onPressed: () => guard(openGuide),
                            icon: const Icon(K.book, color: soft, size: 16),
                            label: txt('Guide', color: soft, size: 13),
                          ),
                        ),
                      if (full) ...[
                        signedButton(viewing!),
                        chatOptions(viewing!),
                      ],
                      if (jobs.keys.any((id) => id != viewing?.id) && !sideOpen)
                        iconButton('Running chats', K.timelapse, toggleSidebar),
                    ], gap: 6),
                  ),
                )
              else if (Platform.isMacOS)
                const SizedBox(height: 28),
              Expanded(
                child: showChat
                    ? (full ? thread(viewing!) : taskHome())
                    : standalone,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> inputSettings() async {
    var pick = budget, related = autoContext;
    if (await dialog(
      'Chat context',
      StatefulBuilder(
        builder: (ctx, update) => vertical([
          field(taskTitle, 'Chat title (optional)'),
          select(
            pick,
            ['Small', 'Balanced', 'Extended'],
            (s) => update(() => pick = s),
            title: 'Context limit',
          ),
          hint(
            'Up to ${pick == 'Small'
                ? '4,000'
                : pick == 'Extended'
                ? '30,000'
                : '12,000'} context characters. Open the input preview before running to check for omissions.',
          ),
          if (directory.isNotEmpty)
            CheckboxListTile(
              value: related,
              contentPadding: EdgeInsets.zero,
              onChanged: (v) => update(() => related = v == true),
              title: label('Include related files and memories'),
              subtitle: hint(
                'Uses local keyword matches and current decisions.',
              ),
            ),
          if (refs.isNotEmpty)
            hint('${refs.length} pinned excerpts take priority.'),
        ]),
      ),
      ok: 'Apply',
    )) {
      budget = pick;
      autoContext = related;
      redraw();
    }
  }
}

extension EditorWorkspace on _DeskState {
  Widget studio() {
    if (directory.isEmpty) return taskHome();
    final d = draft;
    final conflict = d != null && index.docs[activeFile]?.hash != d.doc.hash;
    final canDock =
        MediaQuery.sizeOf(context).width - (sideOpen ? sideSize : 0) > 855;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 52,
                color: paper,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: horizontal([
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final e in tabs.entries)
                            Material(
                              color: e.key == activeFile ? raised : paper,
                              borderRadius: BorderRadius.circular(6),
                              child: horizontal([
                                TextButton.icon(
                                  onPressed: () {
                                    activeFile = e.key;
                                    redraw();
                                  },
                                  icon: Icon(
                                    e.value.doc.markdown
                                        ? K.article_outlined
                                        : K.code,
                                    size: 15,
                                    color: e.value.doc.markdown
                                        ? blue
                                        : const Color(0xff7cb4ed),
                                  ),
                                  label: txt(
                                    '${e.value.dirty ? '• ' : ''}${e.value.doc.name}',
                                    max: 1,
                                    size: 13,
                                  ),
                                ),
                                iconButton(
                                  'Close tab',
                                  K.close,
                                  () => guard(() => closeTab(e.key)),
                                ),
                              ], gap: 0),
                            ),
                        ],
                      ),
                    ),
                  ),
                  iconButton(
                    'View changes and history',
                    K.difference_outlined,
                    () => guard(changes),
                  ),
                  iconButton(
                    'Find and replace',
                    K.find_replace,
                    d?.find.findMode,
                  ),
                  if (d != null && d.doc.markdown)
                    iconButton(
                      d.preview ? 'Edit Markdown' : 'Preview Markdown',
                      d.preview ? K.edit_outlined : K.article_outlined,
                      () {
                        d.preview = !d.preview;
                        redraw();
                      },
                    ),
                  iconButton(
                    'Save and sign',
                    K.save_outlined,
                    d == null ? null : () => guard(saveTab),
                  ),
                  if (canDock)
                    iconButton(
                      wideDock ? 'Hide agent' : 'Show agent',
                      K.magic,
                      () {
                        dockOpen = !dockOpen;
                        redraw();
                      },
                    ),
                ], gap: 4),
              ),
              if (conflict)
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: txt(
                    'Source changed or was removed. Copy your draft before reopening.',
                    color: const Color(0xfff6b352),
                  ),
                ),
              Expanded(
                child: d != null && d.preview
                    ? SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Prose(d.text, copy: copy),
                      )
                    : d?.view(redraw, scale: zoom) ??
                          Center(
                            child: action(
                              'New file',
                              K.note_add_outlined,
                              () => guard(newFile),
                            ),
                          ),
              ),
              const Divider(),
              if (d != null)
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: horizontal([
                    Expanded(
                      child: txt(activeFile, max: 1, size: 12, color: soft),
                    ),
                    iconButton('Show links', K.hub_outlined, () {
                      focus(activeFile);
                      nav('Brain');
                    }),
                    TextButton.icon(
                      onPressed: () {
                        if (!wideDock) {
                          pinDoc();
                          return;
                        }
                        final chosen = d.editor.selectedText;
                        final value = chosen.isEmpty ? d.text : chosen;
                        if (value.trim().isEmpty) {
                          toast('This file is empty.');
                          return;
                        }
                        refs['${d.doc.path}${chosen.isEmpty ? '' : ' · selection'}'] =
                            value;
                        persistContext(null);
                        dockId = null;
                        selectReply(null);
                        location();
                        redraw();
                      },
                      icon: const Icon(K.add_comment_outlined, size: 16),
                      label: const Text('Add to chat'),
                    ),
                  ]),
                ),
            ],
          ),
        ),
        if (wideDock)
          SizedBox(
            width: 344,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(left: BorderSide(color: line)),
              ),
              child: dock(),
            ),
          ),
      ],
    );
  }

  Widget dock() {
    final selected = projectRecords
        .where((r) => r.id == dockId && r.chat)
        .firstOrNull;
    final recent = projectRecords.where((r) => r.chat);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SizedBox(
            height: 52,
            child: horizontal([
              if (selected != null)
                iconButton('Back to chats', K.arrow_back, () {
                  dockId = null;
                  selectReply(null);
                  location();
                  redraw();
                }),
              Expanded(
                child: txt(
                  selected?.title ?? 'Chat',
                  max: 1,
                  weight: FontWeight.w600,
                ),
              ),
              if (selected != null) ...[
                signedButton(selected),
                iconButton(
                  'Full conversation',
                  K.open_in_new,
                  () => nav('Record', record: selected),
                ),
                chatOptions(selected),
              ],
            ], gap: 2),
          ),
        ),
        if (selected != null)
          Expanded(child: thread(selected, dock: true))
        else ...[
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final r in recent)
                  sideLink(
                    r.title,
                    K.chat_bubble_outline,
                    () {
                      dockId = r.id;
                      selectReply(r.id);
                      location(id: r.id);
                      redraw();
                    },
                    false,
                    sub: jobs[r.id]?.status,
                  ),
                if (activeNotes.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  sectionTitle('Project memory'),
                  const SizedBox(height: 8),
                  for (final r in activeNotes.take(4))
                    sideLink(
                      r.title,
                      K.pin,
                      () {
                        refs['Memory · ${r.title}'] = r.first['text'];
                        persistContext(null);
                        redraw();
                      },
                      false,
                      sub: r.first['text'],
                    ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: composer(dock: true),
          ),
        ],
      ],
    );
  }
}
