part of 'main.dart';

const _deletion = Color(0xffff949f),
    _muted = Color(0xffb2b5be),
    _surface = Color(0xff25262a),
    _edge = Color(0xff38393e),
    _code = Color(0xff1b1c20),
    _warning = Color(0xffedbe71);

String _fileCount(int n) => n == 1 ? '1 file changed' : '$n files changed';

Widget _counts(int added, int removed, {bool meter = true}) {
  if (added + removed == 0) return const SizedBox.shrink();
  final n = added == 0
      ? 0
      : removed == 0
      ? 7
      : (7 * added / (added + removed)).round().clamp(1, 6);
  final words = [
    if (added > 0) '$added ${added == 1 ? 'line' : 'lines'} added',
    if (removed > 0) '$removed ${removed == 1 ? 'line' : 'lines'} removed',
  ].join(', ');
  return Tooltip(
    message: words,
    child: Semantics(
      label: words,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 7,
        children: [
          if (added > 0)
            txt(
              '+$added',
              color: green,
              size: 12.5,
              mono: true,
              weight: FontWeight.w600,
            ),
          if (removed > 0)
            txt(
              '−$removed',
              color: _deletion,
              size: 12.5,
              mono: true,
              weight: FontWeight.w600,
            ),
          if (meter)
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                for (int i = 0; i < 7; i++)
                  Container(
                    width: 5,
                    height: 12,
                    decoration: BoxDecoration(
                      color: i < n
                          ? const Color(0xff5ac68b)
                          : const Color(0xffed7e8d),
                      borderRadius: BorderRadius.circular(1.5),
                    ),
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}

Widget _tileIcon(IconData icon, Color color) => Container(
  width: 36,
  height: 36,
  decoration: BoxDecoration(
    color: color.withValues(alpha: .11),
    borderRadius: BorderRadius.circular(10),
  ),
  child: Icon(icon, color: color, size: 19),
);

class _ChangeCard extends StatelessWidget {
  final String status;
  final Obj summary;
  final VoidCallback? inspect;
  const _ChangeCard(this.status, this.summary, this.inspect);
  @override
  Widget build(BuildContext context) {
    final saved = status.startsWith('Committed ');
    final warn = !saved || status.contains(' · ');
    int number(String name) => summary[name] is int ? summary[name] : 0;
    final count = number('count');
    final heading = !saved
        ? 'Changes need review'
        : count == 0
        ? 'Changes saved'
        : _fileCount(count);
    final note = warn ? status.split(' · ').last : 'Saved to Git';
    final color = warn ? _warning : green;
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 3),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 562),
        child: Material(
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: _edge),
            borderRadius: BorderRadius.circular(13),
          ),
          color: _surface,
          child: InkWell(
            onTap: inspect,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
              child: LayoutBuilder(
                builder: (context, c) {
                  final compact =
                      c.maxWidth <
                      420 * MediaQuery.textScalerOf(context).scale(1);
                  return horizontal([
                    if (!compact)
                      _tileIcon(
                        warn ? K.difference_outlined : K.branch,
                        warn ? _warning : blue,
                      ),
                    Expanded(
                      child: vertical([
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 3,
                          children: [
                            txt(heading, weight: FontWeight.w600, size: 14.5),
                            if (saved)
                              _counts(
                                number('added'),
                                number('removed'),
                                meter: !compact,
                              ),
                          ],
                        ),
                        horizontal([
                          if (!warn) Icon(K.check, color: color, size: 15),
                          Expanded(
                            child: txt(
                              note,
                              size: 12.5,
                              color: warn ? color : _muted,
                            ),
                          ),
                        ], gap: 4),
                      ], gap: 3),
                    ),
                    if (inspect != null) ...[
                      if (!compact)
                        txt(
                          'View changes',
                          size: 13,
                          color: blue,
                          weight: FontWeight.w600,
                        ),
                      const Icon(K.chevron_right, size: 16, color: blue),
                    ],
                  ], gap: 10);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChangesView extends StatefulWidget {
  final ChangeSet initial;
  final ValueChanged<String> copy;
  const _ChangesView(this.initial, this.copy);
  @override
  State<_ChangesView> createState() => _ChangesState();
}

class _ChangesState extends State<_ChangesView> {
  late ChangeSet set = widget.initial;
  final opened = <String>{};
  final previews = <String, Future<List<EditLine>>>{};
  final historyKey = GlobalKey();
  final scroll = ScrollController();
  bool inline = false, loading = false;
  String error = '';
  @override
  void initState() {
    super.initState();
    selectFirst();
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void selectFirst() {
    opened.clear();
    previews.clear();
    final first =
        set.files.where((f) => f.kind == 'Edited').firstOrNull ??
        set.files.where((f) => f.status != '??').firstOrNull;
    if (first != null) opened.add(first.path);
  }

  Future<void> history() async {
    if (loading) return;
    try {
      final list = await gitVersions(set.root);
      if (!mounted) return;
      final box = historyKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null) return;
      final overlay =
          Overlay.of(context).context.findRenderObject()! as RenderBox;
      final origin = box.localToGlobal(
        Offset(0, box.size.height + 6),
        ancestor: overlay,
      );
      final id = await showMenu<String>(
        context: context,
        position: RelativeRect.fromRect(
          Rect.fromLTWH(origin.dx - 270, origin.dy, 300, 2),
          Offset.zero & overlay.size,
        ),
        constraints: const BoxConstraints(maxWidth: 360),
        color: paper,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: outline),
        ),
        items: [
          PopupMenuItem(
            value: '',
            child: horizontal([
              const Icon(K.edit_outlined, size: 17),
              Expanded(child: label('Current changes')),
              if (set.version == null) const Icon(K.check, color: green),
            ]),
          ),
          if (list.isNotEmpty) const PopupMenuDivider(),
          for (final v in list)
            PopupMenuItem(
              value: v.id,
              height: 60,
              child: horizontal([
                const Icon(K.branch, size: 16),
                Expanded(
                  child: vertical([
                    txt(v.title, max: 1, weight: FontWeight.w500),
                    hint(pretty(v.date)),
                  ], gap: 1),
                ),
                if (v.id == set.version?.id) const Icon(K.check, color: green),
              ]),
            ),
        ],
      );
      if (!mounted || id == null) return;
      setState(() {
        loading = true;
        error = '';
      });
      final next = await ChangeSet.read(set.root, id.isEmpty ? null : id);
      if (!mounted) return;
      if (scroll.hasClients) scroll.jumpTo(0);
      setState(() {
        set = next;
        selectFirst();
        loading = false;
      });
    } catch (_) {
      if (mounted)
        setState(() {
          error =
              'Could not open this version. Reopen the project and try again.';
          loading = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final compact = size.width < 825 * scale;
    final saved = set.version;
    final files = set.files;
    final wide = !compact && files.any((f) => f.kind == 'Edited');
    final pad = compact ? 16.0 : 24.0;
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: size.width < 670 ? 12 : 36,
        vertical: 24,
      ),
      backgroundColor: _surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: math.min(754, size.height - 60),
          maxWidth: 1040,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 19, 14, 18),
              child: horizontal([
                if (!compact)
                  Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: _tileIcon(
                      saved == null ? K.difference_outlined : K.branch,
                      blue,
                    ),
                  ),
                Expanded(
                  child: vertical([
                    Tooltip(
                      message: saved?.title ?? 'Current changes',
                      child: txt(
                        saved?.title ?? 'Current changes',
                        weight: FontWeight.w600,
                        size: 19,
                        max: 2,
                      ),
                    ),
                    if (saved != null)
                      Wrap(
                        spacing: 9,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 4,
                            children: [
                              const Icon(K.check, color: green, size: 15),
                              txt(
                                'Saved to Git',
                                color: green,
                                size: 12.5,
                                weight: FontWeight.w500,
                              ),
                            ],
                          ),
                          hint(pretty(saved.date)),
                        ],
                      )
                    else
                      hint(path.basename(set.root)),
                  ], gap: 3),
                ),
                KeyedSubtree(
                  key: historyKey,
                  child: compact
                      ? iconButton('Version history', K.history, history)
                      : TextButton.icon(
                          onPressed: history,
                          icon: const Icon(K.history, size: 16, color: _muted),
                          label: txt('History', size: 13, color: _muted),
                        ),
                ),
                if (saved != null)
                  iconButton(
                    'Copy commit ID',
                    K.copy_outlined,
                    () => widget.copy(saved.id),
                  ),
                iconButton(
                  'Close changes',
                  K.close,
                  () => Navigator.pop(context),
                ),
              ], gap: 6),
            ),
            const Divider(),
            if (loading)
              const LinearProgressIndicator(minHeight: 2, color: blue),
            if (error.isNotEmpty)
              Padding(
                padding: EdgeInsets.all(pad),
                child: txt(error, color: _warning),
              ),
            if (files.isEmpty)
              Flexible(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(44),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _tileIcon(K.check, green),
                        const SizedBox(height: 12),
                        label(
                          saved == null
                              ? 'No pending changes'
                              : 'No file changes in this folder',
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else ...[
              Padding(
                padding: EdgeInsets.symmetric(horizontal: pad, vertical: 14),
                child: horizontal([
                  Expanded(
                    child: Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        txt(_fileCount(files.length), weight: FontWeight.w600),
                        _counts(set.added, set.removed, meter: !compact),
                      ],
                    ),
                  ),
                  if (wide)
                    pill(
                      ['Side by side', 'Inline'],
                      inline ? 'Inline' : 'Side by side',
                      (value) => setState(() => inline = value == 'Inline'),
                    ),
                ]),
              ),
              Flexible(
                child: Scrollbar(
                  controller: scroll,
                  child: ListView.separated(
                    key: ObjectKey(set),
                    controller: scroll,
                    shrinkWrap: true,
                    padding: EdgeInsets.fromLTRB(pad, 0, pad, pad),
                    itemCount: files.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final file = files[i];
                      final open = opened.contains(file.path);
                      return _FilePanel(
                        key: ValueKey(file.path),
                        file: file,
                        expanded: open,
                        split: wide && !inline && file.kind == 'Edited',
                        data: open
                            ? previews.putIfAbsent(
                                file.path,
                                () => set.lines(file),
                              )
                            : null,
                        showCounts: files.length > 1,
                        toggle: () => setState(() {
                          if (!opened.remove(file.path)) opened.add(file.path);
                        }),
                      );
                    },
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilePanel extends StatelessWidget {
  final FileChange file;
  final bool expanded, split, showCounts;
  final Future<List<EditLine>>? data;
  final VoidCallback toggle;
  const _FilePanel({
    super.key,
    required this.file,
    required this.expanded,
    required this.split,
    required this.showCounts,
    required this.data,
    required this.toggle,
  });

  @override
  Widget build(BuildContext context) {
    final name = path.posix.basename(file.path);
    final dir = path.posix.dirname(file.path);
    final doc = RegExp(
      r'\.(md|mdx|txt|rst)$',
      caseSensitive: false,
    ).hasMatch(name);
    final color = switch (file.kind) {
      'Added' => green,
      'Deleted' => _deletion,
      'Conflict' => _warning,
      _ => _muted,
    };
    final compact =
        MediaQuery.sizeOf(context).width <
        615 * MediaQuery.textScalerOf(context).scale(1);
    return Material(
      color: _code,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: _edge),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: const Color(0xff2b2c31),
            child: InkWell(
              onTap: toggle,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                child: horizontal([
                  Icon(
                    expanded ? K.expand_more : K.chevron_right,
                    size: 15,
                    color: _muted,
                  ),
                  if (!compact)
                    Icon(
                      doc ? K.article_outlined : K.codeTag,
                      size: 17,
                      color: doc ? blue : const Color(0xff8fbafb),
                    ),
                  Expanded(
                    child: Tooltip(
                      message: file.path,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: ink,
                              ),
                            ),
                            if (!compact && dir != '.')
                              TextSpan(
                                text: '   $dir',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: soft,
                                ),
                              ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (showCounts && !compact)
                    _counts(file.added, file.removed, meter: false),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .09),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: txt(
                      file.status == '??' ? 'New file' : file.kind,
                      color: color,
                      size: 11.5,
                      weight: FontWeight.w600,
                    ),
                  ),
                ]),
              ),
            ),
          ),
          if (expanded)
            FutureBuilder<List<EditLine>>(
              future: data,
              builder: (context, snapshot) {
                Widget note(String s) =>
                    Padding(padding: const EdgeInsets.all(18), child: hint(s));
                if (snapshot.hasError)
                  return note(
                    snapshot.error is Notice
                        ? snapshot.error.toString()
                        : 'Preview unavailable for this file.',
                  );
                if (!snapshot.hasData)
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: LinearProgressIndicator(minHeight: 2, color: blue),
                  );
                final lines = snapshot.requireData;
                if (lines.isEmpty) return note('No text changes to display.');
                return _DiffBody(lines, split);
              },
            ),
        ],
      ),
    );
  }
}

class _DiffBody extends StatefulWidget {
  final List<EditLine> lines;
  final bool split;
  const _DiffBody(this.lines, this.split);
  @override
  State<_DiffBody> createState() => _DiffBodyState();
}

class _DiffBodyState extends State<_DiffBody> {
  int limit = 160;
  static const codeStyle = TextStyle(
    fontFamily: 'Lilex',
    fontSize: 13,
    height: 1.58,
    color: ink,
  );
  static const faint = Color(0xff858a96);
  InlineSpan mark(String text, String? other, Color tone) {
    if (other == null || other.isEmpty || text.isEmpty)
      return TextSpan(text: text);
    int left = 0, right = 0;
    final n = math.min(text.length, other.length);
    while (left < n && text[left] == other[left]) {
      left++;
    }
    while (right < n - left &&
        text[text.length - 1 - right] == other[other.length - 1 - right]) {
      right++;
    }
    if (left + right < 3 ||
        left + right == text.length ||
        RegExp(r'[\uD800-\uDFFF]').hasMatch(text))
      return TextSpan(text: text);
    return TextSpan(
      children: [
        TextSpan(text: text.substring(0, left)),
        TextSpan(
          text: text.substring(left, text.length - right),
          style: TextStyle(backgroundColor: tone.withValues(alpha: .19)),
        ),
        TextSpan(text: text.substring(text.length - right)),
      ],
    );
  }

  Widget cell(EditLine? row, {bool? right, EditLine? other}) {
    if (row == null) return const ColoredBox(color: Color(0xff202125));
    final change = row.added || row.removed;
    final tone = row.added
        ? green
        : row.removed
        ? _deletion
        : faint;
    Widget number(int? i) => SizedBox(
      width: 38,
      child: Text(
        i?.toString() ?? '',
        textAlign: TextAlign.right,
        style: codeStyle.copyWith(fontSize: 11.5, color: change ? tone : faint),
      ),
    );
    return Container(
      color: change ? tone.withValues(alpha: .105) : _code,
      padding: const EdgeInsets.fromLTRB(0, 3, 10, 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectionContainer.disabled(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (right != true) number(row.oldLine),
                if (right != false) number(row.newLine),
                SizedBox(
                  width: 29,
                  child: Text(
                    row.added
                        ? '+'
                        : row.removed
                        ? '−'
                        : '',
                    textAlign: TextAlign.center,
                    style: codeStyle.copyWith(color: tone),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Text.rich(
              mark(
                row.text.isEmpty ? ' ' : slice(row.text, 2500),
                other?.text,
                tone,
              ),
              style: codeStyle,
            ),
          ),
        ],
      ),
    );
  }

  Widget gap() => const ColoredBox(
    color: _surface,
    child: Center(child: Icon(K.more, size: 16, color: soft)),
  );
  @override
  Widget build(BuildContext context) {
    final shown = widget.lines.take(limit).toList();
    final pairs = widget.split
        ? splitChanges(shown)
        : const <(EditLine?, EditLine?)>[];
    Widget columnTitle(String title) => Expanded(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 8, 0, 8),
        child: txt(title, color: _muted, weight: FontWeight.w500, size: 12),
      ),
    );
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.split) ...[
            Row(children: [columnTitle('Before'), columnTitle('After')]),
            const Divider(),
            for (final pair in pairs)
              if (pair.$1?.gap == true)
                gap()
              else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: cell(
                          pair.$1,
                          right: false,
                          other: pair.$2?.added == true ? pair.$2 : null,
                        ),
                      ),
                      const VerticalDivider(width: 1, color: _edge),
                      Expanded(
                        child: cell(
                          pair.$2,
                          right: true,
                          other: pair.$1?.removed == true ? pair.$1 : null,
                        ),
                      ),
                    ],
                  ),
                ),
          ] else ...[
            const SizedBox(height: 6),
            for (final row in shown)
              if (row.gap) gap() else cell(row),
          ],
          const SizedBox(height: 7),
          if (shown.length < widget.lines.length)
            TextButton(
              onPressed: () => setState(() => limit += 160),
              child: txt('Show more lines', color: blue),
            ),
        ],
      ),
    );
  }
}
