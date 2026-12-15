part of 'main.dart';

class _Starter {
  final String title, prompt;
  final IconData icon;
  final Map<String, String Function()> context;
  const _Starter(this.title, this.icon, this.prompt, [this.context = const {}]);
}

extension QuickStart on _DeskState {
  List<_Starter> starters() {
    if (refs.isNotEmpty)
      return [
        const _Starter(
          'Summarize',
          K.article_outlined,
          'Summarize the attached context. Separate decisions from open questions and cite the source of each point.',
        ),
        if (refs.length > 1)
          const _Starter(
            'Compare sources',
            K.compare_arrows,
            'Compare the attached sources. Where do they agree or conflict? Quote the relevant lines and identify what is still unknown.',
          )
        else
          const _Starter(
            'Find gaps',
            K.search,
            'Review the attached material. Which claims lack evidence, and how could I check them?',
          ),
        const _Starter(
          'Plan next steps',
          K.check_box_outlined,
          'Turn the attached material into a short action plan. Put the next decision first and explain how to verify the result.',
        ),
      ];
    const plan = _Starter(
      'Plan a build',
      K.ide,
      'Help me turn an idea into a small working prototype. Ask me what I want to build and who it is for before proposing a plan.',
    );
    const test = _Starter(
      'Test an idea',
      K.bolt,
      'Help me test an idea before I invest time in it. Ask for the idea first, then identify its riskiest assumption and design one quick experiment.',
    );
    final review = agents.containsKey(agent)
        ? const _Starter(
            'Review a project',
            K.codeTag,
            'Review this project without changing files. Explain its structure, identify the biggest risk, and cite the files behind your conclusions.',
          )
        : const _Starter(
            'Review code',
            K.codeTag,
            'Review the code I provide for correctness and edge cases. Ask me for the relevant snippet if it is missing. Suggest a small regression test for each issue.',
          );
    if (directory.isEmpty) return [plan, test, review];
    final choices = <_Starter>[];
    final current = index.docs[activeFile];
    if (current != null && current.text.isNotEmpty && draft?.dirty != true) {
      choices.add(
        _Starter(
          'Review ${lineOf(current.name, 20)}',
          current.markdown ? K.article_outlined : K.codeTag,
          current.markdown
              ? 'Review this document for missing evidence, unclear decisions, and next steps. Cite the relevant passages.'
              : 'Review the attached source for correctness. Show the smallest failing example for each issue and suggest regression tests. Do not edit files.',
          {current.path: () => slice(current.text, 12000)},
        ),
      );
    }
    final tasks = index.docs.values
        .expand((d) => d.pendingTasks.map((line) => '${d.path} · $line'))
        .take(12)
        .toList();
    if (tasks.isNotEmpty) {
      choices.add(
        _Starter(
          'Prioritize tasks',
          K.check_box_outlined,
          'Which open task should I tackle first? Use the attached project tasks to identify dependencies and give me one concrete next step.',
          {'Open tasks': () => tasks.join('\n')},
        ),
      );
    }
    final latest = projectRecords
        .where((r) => r.chat && !r.pending)
        .firstOrNull;
    if (latest != null) {
      choices.add(
        _Starter(
          'Continue last chat',
          K.history,
          'Pick up where our previous discussion ended. Summarize the last decision and suggest the next concrete step.',
          {
            'Chat · ${lineOf(latest.title, 42)}': () =>
                compactHistory(latest.rows),
          },
        ),
      );
    }
    if (useMemory && choices.length < 3) {
      final notes = activeNotes.take(4).toList();
      if (notes.isNotEmpty)
        choices.add(
          _Starter(
            'Review decisions',
            K.layers_outlined,
            'Review the saved project decisions. Which assumptions still need validation? Identify conflicts and propose one next step.',
            {
              'Project decisions': () => notes
                  .map((r) => '${r.title}\n${slice(r.first['text'], 900)}')
                  .join('\n\n'),
            },
          ),
        );
    }
    if (current == null) choices.add(review);
    return [...choices, plan, test].take(3).toList();
  }

  void useStarter(_Starter item) {
    if (taskBody.text.isNotEmpty || sending || locked || !chat) return;
    item.context.forEach((key, value) => addExcerpt(null, key, value()));
    taskBody.value = TextEditingValue(
      text: item.prompt,
      selection: TextSelection.collapsed(offset: item.prompt.length),
    );
    chatFocus.requestFocus();
  }

  Widget suggestions() => ValueListenableBuilder(
    valueListenable: taskBody,
    builder: (_, value, child) => Visibility(
      visible: value.text.isEmpty && !sending,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: child!,
    ),
    child: Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 9,
      children: [
        for (final item in starters())
          Tooltip(
            message: item.context.isEmpty
                ? 'Draft a prompt'
                : 'Draft with ${item.context.keys.join(', ')}',
            child: OutlinedButton.icon(
              onPressed: () => useStarter(item),
              style: OutlinedButton.styleFrom(
                shape: const StadiumBorder(),
                side: const BorderSide(color: Color(0xff3e4046)),
                foregroundColor: ink,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
              ),
              icon: Icon(item.icon, size: 15, color: blue),
              label: txt(
                item.title,
                size: 13,
                color: const Color(0xffd0cfd8),
                weight: FontWeight.w500,
                max: 1,
              ),
            ),
          ),
      ],
    ),
  );

  Future<void> openGuide() async {
    final data = await rootBundle.loadString('Origon-Guide.md');
    if (!mounted || locked) return;
    await showDialog<void>(
      context: context,
      barrierColor: const Color(0x96000000),
      builder: (_) => _Guide(data, copy, switch (page) {
        'Record' => 'Export a receipt',
        'Signatures' || 'Proof' => 'Sign a project',
        'Project' => 'Git and version history',
        'Memory' => 'Use project memory',
        'Brain' => 'Explore project files',
        'Sign' => 'Sign without AI',
        'Verify' => 'Verify a record',
        'Settings' || 'Vault' => 'Protect your vault',
        'Monitor' => 'Monitor public sources',
        _ => 'Start a chat',
      }),
    );
  }
}

class _Guide extends StatefulWidget {
  final String source, topic;
  final ValueChanged<String> copy;
  const _Guide(this.source, this.copy, this.topic);
  @override
  State<_Guide> createState() => _GuideState();
}

class _GuideState extends State<_Guide> {
  late final chapters = <String, String>{
    for (final part in widget.source.split('\n## ').skip(1))
      part.split('\n').first.trim(): part.substring(part.indexOf('\n')).trim(),
  };
  final search = TextEditingController();
  late String current = chapters.containsKey(widget.topic)
      ? widget.topic
      : chapters.keys.first;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  List<String> matches() {
    final terms = search.text.toLowerCase().trim().split(RegExp(r'\s+'));
    final result = chapters.keys.where((k) {
      final text = '$k ${chapters[k]}'.toLowerCase();
      return terms.every(text.contains);
    }).toList();
    if (terms.first.isEmpty &&
        widget.topic != chapters.keys.first &&
        result.remove(widget.topic))
      result.insert(0, widget.topic);
    if (terms.first.isNotEmpty) {
      final best = result
          .where((k) => terms.any(k.toLowerCase().contains))
          .firstOrNull;
      if (best != null) {
        result.remove(best);
        result.insert(0, best);
      }
    }
    return result;
  }

  void filter(String value) {
    setState(() {
      final found = matches();
      if (found.isNotEmpty && (value.isNotEmpty || !found.contains(current)))
        current = found.first;
    });
  }

  @override
  Widget build(BuildContext context) {
    final topics = matches();
    final narrow =
        MediaQuery.sizeOf(context).width <
        820 * MediaQuery.textScalerOf(context).scale(1);
    final searchField = TextField(
      controller: search,
      onChanged: filter,
      autofocus: true,
      decoration: InputDecoration(
        hintText: 'Search guide',
        prefixIcon: const Icon(K.search, size: 16),
        suffixIcon: search.text.isEmpty
            ? null
            : iconButton('Clear search', K.close, () {
                search.clear();
                filter('');
              }),
      ),
    );
    Widget reader() => SingleChildScrollView(
      key: ValueKey(current),
      padding: EdgeInsets.all(narrow ? 18 : 29),
      child: vertical([
        if (!narrow) txt(current, size: 23, weight: FontWeight.w600),
        Prose(chapters[current]!, copy: widget.copy),
      ], gap: 18),
    );
    final empty = Center(child: hint('No matching topics'));
    return Dialog(
      backgroundColor: _surface,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: outline),
      ),
      child: SizedBox(
        width: 945,
        height: 660,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 14, 12),
              child: horizontal([
                const Icon(K.book, color: blue, size: 20),
                Expanded(
                  child: txt('Origon guide', size: 18, weight: FontWeight.w600),
                ),
                iconButton(
                  'Close guide',
                  K.close,
                  () => Navigator.pop(context),
                ),
              ]),
            ),
            const Divider(),
            Expanded(
              child: narrow
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                          child: searchField,
                        ),
                        if (topics.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: current,
                              underline: const SizedBox.shrink(),
                              items: [
                                for (final name in topics)
                                  DropdownMenuItem(
                                    value: name,
                                    child: txt(
                                      name,
                                      weight: FontWeight.w600,
                                      max: 1,
                                    ),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => current = v);
                              },
                            ),
                          ),
                        Expanded(child: topics.isEmpty ? empty : reader()),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: 245,
                          color: const Color(0xff222327),
                          child: Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(14),
                                child: searchField,
                              ),
                              Expanded(
                                child: ListView(
                                  padding: const EdgeInsets.fromLTRB(
                                    10,
                                    0,
                                    10,
                                    16,
                                  ),
                                  children: [
                                    for (final k in topics)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 2,
                                        ),
                                        child: Semantics(
                                          selected: k == current,
                                          button: true,
                                          child: Material(
                                            color: k == current
                                                ? tint
                                                : Colors.transparent,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            child: InkWell(
                                              onTap: () =>
                                                  setState(() => current = k),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 13,
                                                      vertical: 10,
                                                    ),
                                                child: txt(
                                                  k,
                                                  color: k == current
                                                      ? blue
                                                      : const Color(0xffd0cfd8),
                                                  weight: k == current
                                                      ? FontWeight.w600
                                                      : FontWeight.w400,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const VerticalDivider(width: 1, color: line),
                        Expanded(child: topics.isEmpty ? empty : reader()),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
