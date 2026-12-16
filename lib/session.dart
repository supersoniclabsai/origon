part of 'main.dart';

extension WorkSession on _DeskState {
  String get projectSlot => 'new:${scope(directory)}';
  String slotFor(String? id) => id == null ? projectSlot : 'chat:$id';
  File get preferences =>
      File(path.join(vault.file.parent.path, 'desktop.json'));

  void initSession() {
    try {
      if (preferences.existsSync()) {
        final settings = jsonDecode(preferences.readAsStringSync());
        zoom = ((settings['zoom'] as num?) ?? 1).toDouble().clamp(.8, 1.5);
        autoTime = settings['timestamps'] != false;
        autoGit = settings['autoGit'] != false;
        ollamaOnly = settings['ollamaOnly'] == true;
        promptMarks = settings['promptMarks'] == true;
        if (ollamaOnly) {
          api = agent = 'Ollama';
          access = 'API key';
        }
        useMemory = settings['memory'] != false;
      }
    } catch (_) {}
    vault.onSigned = queueTimestamp;
    taskBody.addListener(trackNew);
    taskTitle.addListener(trackNew);
    reply.addListener(trackReply);
    if (!locked) restoreSession();
  }

  void prefChange() {
    try {
      preferences.parent.createSync(recursive: true);
      final tmp = File('${preferences.path}.${uuid()}.tmp');
      tmp.writeAsStringSync(
        jsonEncode({
          'zoom': zoom,
          'timestamps': autoTime,
          'memory': useMemory,
          'autoGit': autoGit,
          'ollamaOnly': ollamaOnly,
          'promptMarks': promptMarks,
        }),
        flush: true,
      );
      tmp.renameSync(preferences.path);
    } catch (_) {
      toast('Could not save settings on this device.');
    }
    redraw();
  }

  void resizeText(int change) {
    zoom = change == 0 ? 1 : ((zoom * 10).round() + change).clamp(8, 15) / 10;
    prefChange();
  }

  void saveLocal(String slot, Obj value) {
    if (locked || restoring) return;
    try {
      book.put(slot, value);
    } catch (_) {
      draftError();
    }
  }

  Obj readLocal(String slot) {
    try {
      return book.get(slot);
    } catch (_) {
      draftError();
      return {};
    }
  }

  void draftError() {
    if (draftWarning) return;
    draftWarning = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !locked)
        toast(
          'Could not access draft storage. Copy your draft before closing.',
        );
    });
  }

  void trackNew() {
    if (restoring || locked) return;
    final value = {'text': taskBody.text, 'title': taskTitle.text};
    if (value['text'] == lastNew && value['title'] == lastTitle) return;
    lastNew = taskBody.text;
    lastTitle = taskTitle.text;
    saveLocal(projectSlot, lastNew.isEmpty && lastTitle.isEmpty ? {} : value);
  }

  void trackReply() {
    if (restoring || locked || replyId == null || reply.text == lastReply)
      return;
    lastReply = reply.text;
    saveLocal(slotFor(replyId), reply.text.isEmpty ? {} : {'text': reply.text});
  }

  void persistContext(String? id) {
    final map = attachments(id);
    saveLocal('context:${slotFor(id)}', {...map});
  }

  Map<String, String> attachments(String? id) {
    if (id == null) return refs;
    return replyContexts.putIfAbsent(
      id,
      () => readLocal('context:${slotFor(id)}').cast<String, String>(),
    );
  }

  void location({String? id}) {
    if (locked || restoring) return;
    saveLocal('session', {'directory': directory, if (id != null) 'id': id});
  }

  void selectReply(String? id) {
    if (replyId == id) return;
    replyId = id;
    lastReply = id == null ? '' : readLocal(slotFor(id))['text'] ?? '';
    reply.text = lastReply;
  }

  void changeDraft(String root) {
    final previous = projectSlot;
    final entering = directory.isEmpty;
    final oldBody = taskBody.text, oldTitle = taskTitle.text;
    final oldRefs = Map<String, String>.of(refs);
    directory = root;
    final draft = readLocal(projectSlot);
    final extra = readLocal('context:$projectSlot');
    final carry =
        entering &&
        previous != projectSlot &&
        draft.isEmpty &&
        extra.isEmpty &&
        (oldBody.isNotEmpty || oldTitle.isNotEmpty || oldRefs.isNotEmpty);
    final saving = restoring;
    restoring = true;
    lastNew = carry ? oldBody : (draft['text'] ?? '');
    lastTitle = carry ? oldTitle : (draft['title'] ?? '');
    taskBody.text = lastNew;
    taskTitle.text = lastTitle;
    refs
      ..clear()
      ..addAll(carry ? oldRefs : extra.cast<String, String>());
    autoContext = false;
    restoring = saving;
    if (carry) {
      try {
        book.put(projectSlot, {'text': oldBody, 'title': oldTitle});
        book.put('context:$projectSlot', oldRefs);
        book.put(previous, {});
        book.put('context:$previous', {});
      } catch (_) {
        draftError();
      }
    }
    location();
  }

  void restoreSession() {
    restoring = true;
    draftWarning = false;
    try {
      book.adopt();
      final current = readLocal('session');
      final root = current['directory'] as String? ?? directory;
      if (root.isNotEmpty &&
          root != directory &&
          Directory(root).existsSync() &&
          Directory(root).resolveSymbolicLinksSync() == root) {
        unawaited(
          guard(
            () => openProject(root, stay: true, initializeRepository: false),
          ),
        );
      } else {
        changeDraft(root == directory ? directory : '');
      }
      final id = current['id'];
      final r = vault.entries.where((e) => e.chat && e.id == id).firstOrNull;
      if (r != null) {
        page = 'Record';
        viewing = r;
        selectReply(r.id);
      }
      timeQueue
        ..clear()
        ..addAll(readLocal('timestamp-queue').cast<String, String>());
      if (!autoTime) timeQueue.clear();
    } catch (_) {
      draftError();
    } finally {
      restoring = false;
    }
    if (timeQueue.isNotEmpty) startStamping();
  }

  void queueTimestamp(Signed r) {
    if (!autoTime || !widget.timeService || locked) return;
    timeQueue[r.hash] = r.id;
    saveLocal('timestamp-queue', timeQueue);
    startStamping();
  }

  void startStamping() {
    if (!widget.timeService ||
        locked ||
        !autoTime ||
        !vault.unlocked ||
        stamping ||
        timeQueue.isEmpty)
      return;
    stampTimer?.cancel();
    stampTimer = Timer(const Duration(milliseconds: 450), processTimestamps);
  }

  Future<void> processTimestamps() async {
    if (stamping || !mounted || locked || !autoTime || timeQueue.isEmpty)
      return;
    final token = vault.generation;
    stamping = true;
    final hash = timeQueue.keys.first;
    final r = vault.entries
        .where(
          (v) =>
              v.id == timeQueue[hash] && v.events.any((e) => e['hash'] == hash),
        )
        .firstOrNull;
    try {
      if (r != null && !r.dates.containsKey(hash)) {
        final result = await timestamp(vault, r, hash: hash);
        if (!mounted || token != vault.generation) return;
        if (viewing?.id == result.id && !external)
          viewing = vault.entries.firstWhere((e) => e.id == result.id);
      }
      timeQueue.remove(hash);
      saveLocal('timestamp-queue', timeQueue);
      stampDelayed = false;
    } catch (_) {
      if (token == vault.generation) {
        stampDelayed = true;
        // One temporary failure should not starve all other records.
        final failed = timeQueue.remove(hash);
        if (failed != null) timeQueue[hash] = failed;
      }
    } finally {
      if (mounted && token == vault.generation) {
        stamping = false;
        redraw();
        if (autoTime && timeQueue.isNotEmpty)
          stampTimer = Timer(
            stampDelayed
                ? const Duration(minutes: 2)
                : const Duration(seconds: 2),
            processTimestamps,
          );
      }
    }
  }

  void timestampSetting(bool v) {
    autoTime = v;
    if (!v) {
      stampTimer?.cancel();
      timeQueue.clear();
      stampDelayed = false;
      saveLocal('timestamp-queue', {});
    }
    prefChange();
  }

  Widget timeControl() => SwitchListTile(
    value: autoTime,
    onChanged: timestampSetting,
    contentPadding: EdgeInsets.zero,
    title: label('Automatic timestamps'),
    subtitle: hint(
      'FreeTSA receives each signed event’s hash and your IP address. Signing stays local.',
    ),
  );
  Widget sizeControl() => horizontal([
    Expanded(child: label('Text size')),
    IconButton(
      tooltip: 'Smaller text',
      onPressed: zoom > .8 ? () => resizeText(-1) : null,
      icon: const Icon(Icons.remove, size: 17),
    ),
    TextButton(
      onPressed: () => resizeText(0),
      child: Text('${(zoom * 100).round()}%'),
    ),
    iconButton('Larger text', K.add, zoom < 1.5 ? () => resizeText(1) : null),
  ]);
}
