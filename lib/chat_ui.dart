part of 'main.dart';

extension ChatInterface on _DeskState {
  PopupMenuEntry<String> option(
    String name,
    IconData icon, {
    bool checked = false,
  }) => PopupMenuItem<String>(
    value: name,
    height: 38,
    child: horizontal([
      Icon(icon, size: 16, color: soft),
      Expanded(child: txt(name, size: 13, max: 1)),
      if (checked) const Icon(K.check, size: 14, color: blue),
    ]),
  );
  Widget menu(
    String tip,
    List<PopupMenuEntry<String>> items,
    ValueChanged<String> choose,
    Widget child,
  ) => PopupMenuButton<String>(
    tooltip: tip,
    position: PopupMenuPosition.under,
    offset: const Offset(0, 4),
    constraints: const BoxConstraints(minWidth: 218, maxWidth: 296),
    itemBuilder: (_) => items,
    onSelected: choose,
    borderRadius: BorderRadius.circular(8),
    child: child,
  );
  Widget tiny(IconData icon) => Padding(
    padding: const EdgeInsets.all(8),
    child: Icon(icon, size: 17, color: soft),
  );
  Widget signedButton(Signed r) => Tooltip(
    message: 'Signature and export',
    child: TextButton.icon(
      onPressed: () => guard(() => showSignature(r)),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 9),
      ),
      icon: const Icon(K.verified_outlined, color: green, size: 16),
      label: txt(
        'Signed',
        size: 13,
        color: const Color(0xffc0d6ca),
        weight: FontWeight.w500,
      ),
    ),
  );
  Widget chatOptions(Signed r) => menu(
    'Chat options',
    [
      option('New chat from here', K.fork_right),
      option('Copy context', K.copy_outlined),
      if (vault.entries.any((x) => x.chat && x.id != r.id))
        option('Copy to chat', K.compare_arrows),
      if (directory.isNotEmpty) option('Save to memory', K.pin),
      option('Chat context', K.layers_outlined),
      if (!jobs.containsKey(r.id)) option('Delete chat', K.close),
    ],
    (choice) {
      switch (choice) {
        case 'New chat from here':
          pin('Chat · ${lineOf(r.title, 42)}', compactHistory(r.rows));
        case 'Copy context':
          copy(compactHistory(r.rows));
        case 'Copy to chat':
          guard(() => transfer(r.title, compactHistory(r.rows), from: r.id));
        case 'Save to memory':
          guard(() => remember(text: compactHistory(r.rows), key: r.title));
        case 'Chat context':
          guard(() => historyOptions(r));
        case 'Delete chat':
          guard(() => remove(r));
      }
    },
    tiny(K.more),
  );

  Future<void> showSignature(Signed r) async {
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: horizontal([
          const Icon(K.verified_outlined, size: 20, color: green),
          Expanded(
            child: txt('Signed locally', size: 18, weight: FontWeight.w600),
          ),
          iconButton('Close', K.close, () => Navigator.of(ctx).pop()),
        ]),
        content: SizedBox(
          width: 450,
          child: SingleChildScrollView(
            child: vertical([
              label(
                '${r.first['owner']} · ${r.rows.length} ${r.rows.length == 1 ? 'message' : 'messages'}',
              ),
              hint('${pretty(r.rows.last['date'])} · ${r.first['provider']}'),
              if (r.dates[r.hash] != null)
                txt('FreeTSA · ${r.dates[r.hash]}', size: 13, color: green),
              if (timeQueue.containsKey(r.hash))
                hint(
                  stampDelayed
                      ? 'Signed locally. Timestamp pending. Origon will retry.'
                      : 'Requesting timestamp…',
                ),
              if (r.dates[r.hash] == null &&
                  !timeQueue.containsKey(r.hash) &&
                  !jobs.containsKey(r.id))
                Align(
                  alignment: Alignment.centerLeft,
                  child: action(
                    'Add timestamp',
                    K.schedule,
                    () => Navigator.of(ctx).pop('stamp'),
                  ),
                ),
              const Divider(),
              label('Export'),
              linkRow(
                'Signed receipt',
                'Excludes message text',
                K.verified_user_outlined,
                () => Navigator.of(ctx).pop('Receipt'),
              ),
              linkRow(
                'Full record',
                'Signed JSON with all messages',
                K.code,
                () => Navigator.of(ctx).pop('Full record'),
              ),
              linkRow(
                'Reading copy',
                'HTML with all messages',
                K.article_outlined,
                () => Navigator.of(ctx).pop('Reading copy'),
              ),
              ExpansionTile(
                title: label('Signature details'),
                tilePadding: EdgeInsets.zero,
                children: [
                  vertical([
                    label('Ed25519 public key'),
                    SelectableText(
                      r.pub,
                      style: const TextStyle(fontFamily: 'Lilex', fontSize: 12),
                    ),
                    label('Latest event · SHA-256'),
                    SelectableText(
                      r.hash,
                      style: const TextStyle(fontFamily: 'Lilex', fontSize: 12),
                    ),
                    label(r.first['license']),
                    SelectableText(r.first['notice']),
                    for (final (i, row) in r.rows.indexed)
                      entry(r, i, row, false),
                  ]),
                ],
              ),
            ], gap: 8),
          ),
        ),
      ),
    );
    if (next == 'stamp') {
      if (await stampConsent()) await stampRecord(r);
    } else if (next != null) {
      await export(r, next);
    }
  }

  Future<void> historyOptions(Signed r) async {
    var pick = budget;
    final route = approved[r.id];
    var allow = route != null;
    if (await dialog(
      'Chat context',
      StatefulBuilder(
        builder: (ctx, update) => vertical([
          label('${r.first['provider']} · ${r.first['model']}'),
          hint(
            '${projectName(r).isEmpty ? 'History to include' : 'History to include from ${projectName(r)}'}',
          ),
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
                : '12,000'} characters from this chat.',
          ),
          if (route != null)
            CheckboxListTile(
              value: allow,
              onChanged: (v) => update(() => allow = v == true),
              contentPadding: EdgeInsets.zero,
              title: label('Send follow-ups without asking again'),
            ),
        ]),
      ),
      ok: 'Apply',
    )) {
      if (!allow || pick != budget) approved.remove(r.id);
      budget = pick;
      redraw();
    }
  }

  Widget agentMenu() {
    if (ollamaOnly)
      return action('Ollama', K.api, () => guard(() => configure('Ollama')));
    PopupMenuEntry<String> category(String s) =>
        PopupMenuItem<String>(height: 30, enabled: false, child: hint(s));
    return menu(
      'Choose agent',
      [
        category('My subscription'),
        for (final key in agents.keys)
          option(key, K.terminal, checked: agent == key),
        const PopupMenuDivider(),
        option('Origon credits', K.toll, checked: agent == 'Origon credits'),
        const PopupMenuDivider(),
        category('API key or local model'),
        for (final key in names.keys) option(key, K.api, checked: agent == key),
      ],
      (key) {
        if (key == 'Origon credits') {
          switchAccess(key);
        } else if (agents.containsKey(key)) {
          myAgent = key;
          switchAccess('My subscription');
        } else {
          api = key;
          switchAccess('API key');
        }
        agent = key;
        redraw();
      },
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Flexible(
              child: txt(agent, max: 1, size: 13, weight: FontWeight.w500),
            ),
            const Icon(K.expand_more, size: 14, color: soft),
          ],
        ),
      ),
    );
  }

  Future<void> attachContext(String? id) async {
    final items = attachments(id);
    final file = (await pickFiles()).firstOrNull;
    if (file == null) return;
    final token = vault.generation;
    final data = await textFile(file);
    vault.check(token);
    final key = path.basename(file);
    if (items.containsKey(key) && items[key] != data) {
      if (!await dialog(
        'Replace $key?',
        txt('A different file with the same name is already attached.'),
        ok: 'Replace',
      ))
        return;
    }
    items[key] = data;
    persistContext(id);
    if (id != null) approved.remove(id);
    redraw();
  }

  Widget composerOptions([Signed? chat]) => menu(
    'Add context and options',
    [
      option('Attach text or PDF', K.attach_file),
      if (vault.entries.any(
        (r) =>
            r.id != chat?.id &&
            (r.chat || r.first['license'] == 'Project memory'),
      ))
        option('Add from chat or memory', K.chat_outlined),
      if (chat == null) ...[
        option('Context', K.layers_outlined, checked: autoContext),
        option('Usage notice', K.fingerprint),
        const PopupMenuDivider(),
        option('Agent settings', K.settings_outlined),
      ],
    ],
    (v) => guard(() async {
      switch (v) {
        case 'Attach text or PDF':
          await attachContext(chat?.id);
        case 'Add from chat or memory':
          await bringContext(chat?.id);
        case 'Context':
          await inputSettings();
        case 'Usage notice':
          await usage();
        case 'Agent settings':
          await configure(agent);
      }
    }),
    tiny(K.add),
  );

  Widget composer({Signed? record, bool dock = false}) {
    final fresh = record == null;
    final input = fresh ? taskBody : reply;
    final name = fresh ? agent : effective(record.first['provider']);
    final local = agents.containsKey(name);
    final job = record == null ? null : jobs[record.id];
    void send() {
      if (job != null ||
          sending ||
          input.text.trim().isEmpty ||
          input.value.composing.isValid && !input.value.composing.isCollapsed)
        return;
      guard(() => submit(existing: record));
    }

    final textBox = Padding(
      padding: const EdgeInsets.fromLTRB(6, 1, 6, 0),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter, shift: true): () {
            final v = input.value;
            final sel = v.selection.isValid
                ? v.selection
                : TextSelection.collapsed(offset: v.text.length);
            if (v.composing.isValid && !v.composing.isCollapsed) return;
            final after = v.text.replaceRange(sel.start, sel.end, '\n');
            input.value = TextEditingValue(
              text: after,
              selection: TextSelection.collapsed(offset: sel.start + 1),
            );
          },
          const SingleActivator(
            LogicalKeyboardKey.enter,
            includeRepeats: false,
          ): send,
          const SingleActivator(
            LogicalKeyboardKey.numpadEnter,
            includeRepeats: false,
          ): send,
        },
        child: TextField(
          key: ValueKey('input-${record?.id ?? "new"}'),
          controller: input,
          focusNode: chatFocus,
          autofocus: !dock,
          minLines: fresh ? 2 : 1,
          maxLines: dock ? 4 : 8,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontSize: 15, height: 1.5),
          decoration: InputDecoration(
            isCollapsed: true,
            filled: false,
            contentPadding: EdgeInsets.zero,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            border: InputBorder.none,
            hintStyle: const TextStyle(fontSize: 15, color: soft),
            hintText: fresh
                ? 'Ask anything or describe a task…'
                : 'Message $name…',
          ),
        ),
      ),
    );
    final sendButton = job != null
        ? Tooltip(
            message: 'Stop',
            child: IconButton(
              onPressed: () {
                job.stop();
                redraw();
              },
              icon: const Icon(K.stop_circle_outlined, size: 17, color: ink),
            ),
          )
        : ValueListenableBuilder(
            valueListenable: input,
            builder: (_, current, child) {
              final enabled = current.text.trim().isNotEmpty && !sending;
              return IconButton(
                tooltip: 'Send',
                style: IconButton.styleFrom(
                  backgroundColor: enabled ? accent : const Color(0xff434449),
                  disabledBackgroundColor: const Color(0xff414247),
                  shape: const CircleBorder(),
                  fixedSize: const Size.square(33),
                ),
                onPressed: enabled ? send : null,
                icon: Icon(
                  K.arrow_upward,
                  size: 17,
                  color: enabled ? Colors.white : soft,
                ),
              );
            },
          );
    return ListenableBuilder(
      listenable: chatFocus,
      builder: (_, child) => Container(
        padding: fresh
            ? const EdgeInsets.fromLTRB(11, 14, 11, 10)
            : const EdgeInsets.fromLTRB(12, 11, 11, 11),
        decoration: BoxDecoration(
          color: const Color(0xff2b2c30),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: chatFocus.hasFocus
                ? const Color(0xff595961)
                : const Color(0xff414247),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 16,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: child,
      ),
      child: !fresh
          ? vertical([
              if (attachments(record.id).isNotEmpty)
                attachedItems(record.id, dock),
              horizontal([
                composerOptions(record),
                Expanded(child: textBox),
                sendButton,
              ], gap: 4),
            ], gap: 6)
          : vertical([
              if (refs.isNotEmpty || autoContext) attachedItems(null, dock),
              textBox,
              horizontal([
                composerOptions(),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: agentMenu(),
                  ),
                ),
                if (local && name != 'Antigravity')
                  menu(
                    'Agent permissions',
                    [
                      option('Review', K.book, checked: !edit),
                      option('Agent defaults', K.terminal, checked: edit),
                    ],
                    (v) {
                      edit = v == 'Agent defaults';
                      redraw();
                    },
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 7,
                        horizontal: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          txt(
                            edit ? 'Agent defaults' : 'Review',
                            size: 12,
                            color: edit ? blue : soft,
                          ),
                          const Icon(K.expand_more, color: soft, size: 13),
                        ],
                      ),
                    ),
                  ),
                sendButton,
              ], gap: 4),
            ], gap: 12),
    );
  }

  Widget taskHome() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 708),
        child: vertical([
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                symbol(38),
                txt('Origon', size: 28, weight: FontWeight.w600),
              ],
            ),
          ),
          composer(),
          suggestions(),
          Center(
            child: Tooltip(
              message: autoTime
                  ? 'FreeTSA receives event hashes and your IP.'
                  : 'Signed on this device.',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  const Icon(K.verified_outlined, size: 15, color: blue),
                  Flexible(
                    child: txt(
                      'Every prompt and reply is signed with your key.',
                      size: 13,
                      color: soft,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ], gap: 24),
      ),
    ),
  );

  Widget thread(Signed record, {bool dock = false}) {
    final job = jobs[record.id];
    final here =
        directory.isNotEmpty &&
        contextOf(record.first)['scope'] == scope(directory);
    final double gutter = dock ? 12 : 30;
    Widget column(Widget body) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 746),
        child: SizedBox(width: double.infinity, child: body),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ChatTimeline(
            key: ValueKey(record.id),
            record: record,
            here: here,
            gutter: gutter,
            job: job,
            onCopy: copy,
            onArtifact: copyArtifact,
            onGit: (id) => guard(
              () => changes(
                id.startsWith('Committed ') ? id.split(' ')[1] : null,
              ),
            ),
            onPin: (text) =>
                guard(() => remember(text: text, key: record.title)),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(gutter, 8, gutter, dock ? 12 : 26),
          child: column(
            job == null && record.pending
                ? box(
                    horizontal([
                      Expanded(
                        child: txt(
                          errors[record.id] ?? 'No reply was saved.',
                          color: soft,
                          size: 13,
                        ),
                      ),
                      action(
                        'Retry',
                        K.refresh,
                        () =>
                            guard(() => submit(existing: record, retry: true)),
                      ),
                    ]),
                    pad: 12,
                  )
                : composer(record: record, dock: dock),
          ),
        ),
      ],
    );
  }
}

class ChatTimeline extends StatefulWidget {
  final Signed record;
  final bool here;
  final Job? job;
  final double gutter;
  final ValueChanged<String> onCopy, onPin, onGit;
  final void Function(String, String)? onArtifact;
  const ChatTimeline({
    required this.record,
    required this.here,
    required this.job,
    required this.gutter,
    required this.onCopy,
    this.onArtifact,
    required this.onPin,
    required this.onGit,
    super.key,
  });
  @override
  State<ChatTimeline> createState() => _TimelineState();
}

class _TimelineState extends State<ChatTimeline> {
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ChatTimeline old) {
    super.didUpdateWidget(old);
    if (widget.record.hash != old.record.hash) {
      final atBottom = !scroll.hasClients || scroll.position.extentAfter < 100;
      if (atBottom || widget.record.pending) {
        final before = scroll.hasClients
            ? scroll.position.maxScrollExtent
            : 0.0;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !scroll.hasClients) return;
          final pos = scroll.position;
          // Keep the beginning of a long answer visible.
          final end = widget.record.pending
              ? pos.maxScrollExtent
              : math.min(
                  pos.maxScrollExtent,
                  before + math.max(0.0, pos.viewportDimension - 88),
                );
          scroll.jumpTo(end);
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients)
        scroll.jumpTo(scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.record;
    return SingleChildScrollView(
      controller: scroll,
      padding: EdgeInsets.fromLTRB(widget.gutter, 18, widget.gutter, 14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 746),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, row) in r.rows.indexed)
                ChatLine(
                  key: ValueKey(r.events[i]['hash']),
                  text: messageBody(row),
                  locator: (r.events[i]['hash'] as String).substring(0, 24),
                  git: gitCaption(row['responseID'] ?? ''),
                  summary: contextOf(row)['changes'] is Obj
                      ? contextOf(row)['changes'] as Obj
                      : {},
                  inspect: widget.here
                      ? () => widget.onGit(row['responseID'])
                      : null,
                  mine: row['type'] == 'prompt',
                  copy: widget.onCopy,
                  artifact: widget.onArtifact == null
                      ? null
                      : (value) {
                          final sha = digest(value);
                          final matched = (row['files'] as List).any(
                            (f) => f['digest'] == sha,
                          );
                          final event = r.events[i]['hash'] as String;
                          widget.onArtifact!(
                            value,
                            matched
                                ? artifactId(event, sha)
                                : event.substring(0, 24),
                          );
                        },
                  pin: widget.here ? widget.onPin : null,
                  signed: () => widget.onCopy(wire(r.events[i], r.pub)),
                ),
              if (widget.job != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: horizontal([
                    const SizedBox.square(
                      dimension: 14,
                      child: CircularProgressIndicator(
                        color: blue,
                        strokeWidth: 1.6,
                      ),
                    ),
                    hint(widget.job!.status),
                  ]),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChatLine extends StatefulWidget {
  final bool mine;
  final String text, git;
  final String? locator;
  final Obj summary;
  final VoidCallback signed;
  final VoidCallback? inspect;
  final ValueChanged<String> copy;
  final ValueChanged<String>? pin, artifact;
  const ChatLine({
    this.locator,
    this.artifact,
    required this.text,
    required this.git,
    required this.summary,
    required this.inspect,
    required this.mine,
    required this.signed,
    required this.copy,
    required this.pin,
    super.key,
  });
  @override
  State<ChatLine> createState() => _LineState();
}

class _LineState extends State<ChatLine> {
  bool active = false, focused = false;
  Future<void> review(String value, {bool code = false}) async {
    final id = widget.locator!;
    final plain = !code && canMarkProse(value);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Copy with watermark?'),
        content: Text(
          plain
              ? 'Adds an invisible tag for local comparison. Other apps can remove it.'
              : 'For review only. This copy contains extra spaces and tabs that may change code behavior. Use Copy code for runnable text.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Copy for review'),
          ),
        ],
      ),
    );
    if (yes == true && mounted)
      widget.copy(plain ? markProse(value, id) : reviewCopy(value, id));
  }

  @override
  Widget build(BuildContext context) {
    final mine = widget.mine;
    final visible =
        active || focused || MediaQuery.accessibleNavigationOf(context);
    final text = widget.text;
    const style = TextStyle(
      fontSize: 15.5,
      height: 1.55,
      color: ink,
      fontFeatures: sansFeatures,
    );
    return Semantics(
      container: true,
      label: mine ? 'You' : 'Assistant',
      child: Focus(
        onFocusChange: (v) {
          if (mounted) setState(() => focused = v);
        },
        canRequestFocus: false,
        child: MouseRegion(
          onEnter: (_) => setState(() => active = true),
          onExit: (_) => setState(() => active = false),
          child: Column(
            crossAxisAlignment: mine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (mine)
                FractionallySizedBox(
                  widthFactor: .85,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xff303136),
                        borderRadius: BorderRadius.circular(17),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: SelectableText(text, style: style),
                    ),
                  ),
                )
              else
                Prose(
                  text,
                  copy: widget.copy,
                  copyCode: widget.artifact,
                  review: widget.locator == null
                      ? null
                      : (raw) => review(raw, code: true),
                ),
              if (!mine && widget.git.isNotEmpty)
                _ChangeCard(widget.git, widget.summary, widget.inspect),
              IgnorePointer(
                ignoring: !visible,
                child: AnimatedOpacity(
                  alwaysIncludeSemantics: true,
                  opacity: visible ? 1 : 0,
                  duration: const Duration(milliseconds: 110),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      iconButton(
                        'Copy message',
                        K.copy_outlined,
                        () => (mine
                            ? widget.copy
                            : widget.artifact ?? widget.copy)(text),
                      ),
                      if (mine)
                        iconButton(
                          'Copy signed prompt',
                          K.fingerprint,
                          widget.signed,
                        ),
                      if (!mine && widget.locator != null)
                        iconButton(
                          'Copy response for review with watermark',
                          K.fingerprint,
                          () => review(text),
                        ),
                      if (widget.pin != null)
                        iconButton(
                          'Save to memory',
                          K.pin,
                          () => widget.pin!(text),
                        ),
                    ],
                  ),
                ),
              ),
              if (!mine) const SizedBox(height: 15),
            ],
          ),
        ),
      ),
    );
  }
}
