// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'icons.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'engine.dart';
import 'agents.dart';
import 'art.dart';
import 'brain.dart';
import 'studio.dart';
import 'monitor.dart';
import 'trace.dart';
import 'file_marks.dart';
import 'desktop.dart';
import 'notebook.dart';
import 'prose.dart';
import 'practice.dart';
import 'versioning.dart';
import 'provenance.dart';
import 'visual_match.dart';
part 'proof_ui.dart';
part 'session.dart';
part 'context_ui.dart';
part 'project_ui.dart';
part 'shell.dart';
part 'chat_ui.dart';
part 'change_ui.dart';
part 'start.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final cert = await rootBundle.loadString('Resources/freetsa.pem');
  final v = Vault(File(path.join(appData, 'Vault.origon')), cert);
  runApp(Origon(v, timeService: true));
}

class Origon extends StatelessWidget {
  final Vault vault;
  final bool timeService;
  const Origon(this.vault, {super.key, this.timeService = false});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Origon',
      theme: desktopTheme(),
      home: Desk(vault, timeService: timeService),
    );
  }
}

class Desk extends StatefulWidget {
  final Vault vault;
  final bool timeService;
  const Desk(this.vault, {super.key, required this.timeService});
  @override
  State<Desk> createState() => _DeskState();
}

class _DeskState extends State<Desk> {
  Future<void> loadFolder(String dir) => openProject(dir);
  Vault get vault => widget.vault;
  final taskBody = TextEditingController(),
      taskTitle = TextEditingController(),
      signBody = TextEditingController(),
      signTitle = TextEditingController();
  TextEditingController get body => signBody;
  TextEditingController get title => signTitle;
  final reply = TextEditingController(),
      pass = TextEditingController(),
      query = TextEditingController(),
      source = TextEditingController(),
      handle = TextEditingController();
  final files = <Obj>[];
  final resolved = <String, String>{},
      keys = <String, String>{},
      names = {...models},
      dirs = <String, String>{},
      errors = <String, String>{};
  final jobs = <String, Job>{};
  final mainScroll = ScrollController();
  final compareTextScroll = ScrollController();
  final lookup = TextEditingController(), recall = TextEditingController();
  final tabs = <String, Draft>{};
  Draft? get draft => tabs[activeFile];
  Index index = Index();
  Timer? watcher, debounce;
  String activeFile = '',
      center = '',
      section = 'All folders',
      brainTab = 'Map',
      memoryTerm = '',
      fileTerm = '',
      budget = 'Balanced';
  int mapOffset = 0, revision = 0;
  bool indexing = false, autoContext = false;
  List<Doc> matches = [];
  final refs = <String, String>{};
  double sideSize = 232;
  final chatFocus = FocusNode();
  final approved = <String, String>{};
  late final book = Notebook(vault);
  late final projectLog = ProjectLog(vault);
  ProjectProof? publicProof;
  String? selectedVersion;
  int versionLimit = 40;
  String? projectIssue;
  String? failedScope;
  final replyContexts = <String, Map<String, String>>{};
  final timeQueue = <String, String>{};
  Timer? stampTimer;
  bool ollamaOnly = false,
      promptMarks = false,
      autoGit = true,
      autoTime = true,
      stampDelayed = false,
      stamping = false,
      useMemory = true;
  double zoom = 1;
  bool restoring = false, draftWarning = false;
  String lastNew = '', lastTitle = '', lastReply = '';
  String? replyId;
  bool sending = false;
  bool sideOpen = true, dockOpen = true;
  String page = 'Workspace',
      kind = 'Content',
      access = 'My subscription',
      agent = 'Codex',
      dest = 'OpenAI',
      directory = '',
      license = 'Confidential',
      notice = defaultNotice,
      filterId = '',
      monitorTab = 'Publications',
      analysis = '',
      creditHost = 'http://127.0.0.1:8771',
      creditToken = '',
      creditModel = '',
      creditLabel = 'Connect to Origon',
      search = '';
  String? busy;
  bool edit = false, scanning = false, weekly = false, locked = false;
  Signed? viewing;
  bool external = false;
  Timer? clock;
  DateTime lastActivity = DateTime.now(), lastScan = DateTime(2001);
  final collapsed = <String>{};
  String? dockId;
  bool get wideDock =>
      dockOpen &&
      MediaQuery.sizeOf(context).width - (sideOpen ? sideSize : 0) > 855;
  bool get chat => page == 'Workspace';
  File get prefs => File(path.join(vault.file.parent.path, 'monitor.json'));
  @override
  void initState() {
    super.initState();
    locked = vault.exists && !vault.unlocked;
    source.addListener(() {
      if (source.text != comparedText) {
        comparedText = null;
        fileLocator = null;
        compareName = 'Pasted text';
      }
    });
    detect();
    initSession();
    loadSchedule();
    desktop.setMethodCallHandler((m) async {
      if (m.method == 'lock') lock();
      return null;
    });
    HardwareKeyboard.instance.addHandler(activity);
    clock = Timer.periodic(const Duration(seconds: 20), (_) {
      if (vault.unlocked &&
          DateTime.now().difference(lastActivity).inMinutes >= 15) {
        lock();
        return;
      }
      if (weekly &&
          vault.unlocked &&
          !scanning &&
          busy == null &&
          DateTime.now().difference(lastScan).inDays >= 7) {
        scanNow(scheduled: true);
      }
    });
  }

  bool activity(KeyEvent e) {
    lastActivity = DateTime.now();
    return false;
  }

  @override
  void dispose() {
    stampTimer?.cancel();
    vault.onSigned = null;
    watcher?.cancel();
    debounce?.cancel();
    for (final d in tabs.values) {
      d.release();
    }
    clock?.cancel();
    HardwareKeyboard.instance.removeHandler(activity);
    desktop.setMethodCallHandler(null);
    for (final c in [
      taskBody,
      taskTitle,
      signBody,
      signTitle,
      pass,
      reply,
      query,
      source,
      handle,
      pasted,
      lookup,
      recall,
    ]) {
      c.dispose();
    }
    chatFocus.dispose();
    mainScroll.dispose();
    compareTextScroll.dispose();
    super.dispose();
  }

  void detect() {
    resolved.clear();
    for (final e in agents.entries) {
      final found = findTool(e.value);
      if (found != null) resolved[e.key] = found;
    }
    if (access == 'My subscription' &&
        resolved.isNotEmpty &&
        !resolved.containsKey(agent))
      agent = resolved.keys.first;
  }

  void loadSchedule() {
    try {
      final d = jsonDecode(prefs.readAsStringSync());
      weekly = d['weekly'] == true;
      watchHandle = d['github'];
      handle.text = watchHandle;
      lastScan = DateTime.parse(d['last']);
    } catch (_) {}
  }

  void saveSchedule() {
    prefs.parent.createSync(recursive: true);
    prefs.writeAsStringSync(
      jsonEncode({
        'weekly': weekly,
        'github': weekly ? watchHandle : '',
        'last': lastScan.toIso8601String(),
      }),
    );
  }

  void redraw() {
    if (mounted) setState(() {});
  }

  bool saveFeedback = false;
  void toast(String message, {VoidCallback? review}) {
    if (!mounted || locked) return;
    saveFeedback = review != null;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: review == null
              ? null
              : SnackBarAction(
                  label: 'View changes',
                  textColor: blue,
                  onPressed: review,
                ),
          behavior: SnackBarBehavior.floating,
          width: 450,
          duration: const Duration(seconds: 4),
        ),
      );
  }

  String error(Object e) => switch (e) {
    Notice() => e.text,
    SocketException() => 'Connection failed. Check the service and network.',
    TimeoutException() => 'The service did not respond in time.',
    FileSystemException() =>
      'Cannot access this file. Check its location and permissions.',
    ProcessException() => 'Could not start the agent. Check its installation.',
    _ => 'Could not process the data. Check the file, response or settings.',
  };
  Future<void> guard(Future<void> Function() task) async {
    try {
      await task();
    } catch (e) {
      toast(error(e));
    }
  }

  void lock() {
    if (!mounted) return;
    for (final j in jobs.values) {
      j.stop();
    }
    jobs.clear();
    publicProof = null;
    selectedVersion = null;
    projectIssue = null;
    failedScope = null;
    replyId = null;
    approved.clear();
    restoring = true;
    lastReply = lastNew = lastTitle = '';
    timeQueue.clear();
    stampTimer?.cancel();
    stampDelayed = stamping = false;
    replyContexts.clear();
    sending = false;
    dockId = null;
    keys.clear();
    dirs.clear();
    errors.clear();
    files.clear();
    vault.clear();
    refs.clear();
    pasted.clear();
    recall.clear();
    memoryTerm = '';
    autoContext = false;
    creditToken = '';
    creditModel = '';
    creditLabel = 'Connect to Origon';
    busy = null;
    for (final c in [
      taskBody,
      taskTitle,
      signBody,
      signTitle,
      reply,
      query,
      pass,
      source,
    ]) {
      c.clear();
    }
    filterId = '';
    analysis = '';
    search = '';
    notice = defaultNotice;
    license = 'Confidential';

    edit = false;
    viewing = null;
    external = false;
    page = 'Workspace';
    locked = vault.exists;
    restoring = false;
    Navigator.of(context).popUntil((route) => route.isFirst);
    ScaffoldMessenger.of(context).clearSnackBars();
    redraw();
  }

  void nav(String next, {Signed? record, bool outside = false}) {
    if (saveFeedback && page != next) {
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      saveFeedback = false;
    }
    if (next != 'Proof') publicProof = null;
    versionLimit = 40;
    selectedVersion = null;
    page = next;
    viewing = record;
    external = outside;
    selectReply(
      next == 'Project'
          ? dockId
          : record?.chat == true && !outside
          ? record!.id
          : null,
    );
    if (chat || replyId != null) location(id: replyId);
    if (chat || replyId != null && next == 'Record') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !locked && page == next && chatFocus.context != null)
          chatFocus.requestFocus();
      });
    }
    if (mainScroll.hasClients) mainScroll.jumpTo(0);
    redraw();
  }

  Future<bool> dialog(
    String heading,
    Widget content, {
    String ok = 'Continue',
    String? Function()? validate,
    bool cancel = true,
  }) async {
    String issue = '';
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
              title: txt(heading, size: 18, weight: FontWeight.w700),
              content: SizedBox(
                width: 400,
                child: SingleChildScrollView(
                  child: vertical([
                    content,
                    if (issue.isNotEmpty)
                      txt(issue, color: Colors.red.shade800, size: 13),
                  ]),
                ),
              ),
              actions: [
                if (cancel)
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel'),
                  ),
                FilledButton(
                  onPressed: () {
                    final msg = validate?.call();
                    if (msg != null) {
                      update(() => issue = msg);
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  child: Text(ok),
                ),
              ],
            ),
          ),
        ) ??
        false;
  }

  Future<bool> ensure() async {
    if (vault.unlocked) return true;
    if (locked || busy != null) return false;
    final n = TextEditingController(),
        p = TextEditingController(),
        check = TextEditingController();
    final yes = await dialog(
      'Create a local vault',
      vertical([
        field(n, 'Signing name', autofocus: true),
        field(p, 'Vault password', secret: true),
        field(check, 'Confirm password', secret: true),
        StatefulBuilder(
          builder: (_, update) => SwitchListTile(
            title: label('Automatic timestamps'),
            subtitle: hint('FreeTSA sees hashes and your IP address.'),
            contentPadding: EdgeInsets.zero,
            value: autoTime,
            onChanged: (v) => update(() => timestampSetting(v)),
          ),
        ),
        hint(
          'Use at least 10 characters. Your name is self-declared. Losing this password means losing access to the signing key and history.',
        ),
      ]),
      ok: 'Create vault',
      validate: () => n.text.trim().isEmpty
          ? 'Enter a name.'
          : p.text.runes.length < 10
          ? 'Use at least 10 characters.'
          : p.text != check.text
          ? 'Passwords do not match.'
          : null,
    );
    if (!yes) return false;
    busy = 'Creating vault';
    redraw();
    try {
      await vault.create(n.text, p.text);
      book.adopt();
      lastActivity = DateTime.now();
      return true;
    } finally {
      busy = null;
      redraw();
    }
  }

  String loginError = '';
  Future<void> unlock({File? backup}) async {
    if (busy != null) return;
    busy = 'Opening vault';
    loginError = '';
    redraw();
    try {
      await vault.open(pass.text, backup: backup);
      pass.clear();
      locked = false;
      restoreSession();
      lastActivity = DateTime.now();
    } catch (e) {
      loginError = error(e);
      if (!locked) toast(loginError);
    } finally {
      busy = null;
      redraw();
    }
  }

  Future<void> restore() async {
    final file = (await pickFiles()).firstOrNull;
    if (file == null) return;
    if (await dialog(
      'Restore backup',
      field(pass, 'Original password', secret: true, autofocus: true),
      ok: 'Restore',
    ))
      await unlock(backup: File(file));
    pass.clear();
  }

  Future<void> usage() async {
    var chosen = license;
    final t = TextEditingController(text: notice);
    final ok = await dialog(
      'Usage notice',
      StatefulBuilder(
        builder: (ctx, update) => vertical([
          select(
            chosen,
            terms.keys.toList(),
            (s) => update(() {
              chosen = s;
              if (s != 'Custom') t.text = terms[s]!;
            }),
          ),
          TextField(
            controller: t,
            minLines: 5,
            maxLines: 7,
            decoration: const InputDecoration(labelText: 'Notice text'),
            onChanged: (_) => update(() => chosen = 'Custom'),
          ),
          hint(
            'Included in signed prompts and exports. The notice cannot change provider terms on its own or grant a patent.',
          ),
        ]),
      ),
      ok: 'Apply',
      validate: () => t.text.trim().isEmpty ? 'Enter a notice.' : null,
    );
    if (ok) {
      license = chosen;
      notice = t.text.trim();
      redraw();
    }
  }

  Future<bool> stampConsent() => dialog(
    'External timestamp',
    txt(
      'FreeTSA receives the event hash and sees your IP address. It can confirm existence by a given time. It does not certify authorship or issue an ICP-Brasil timestamp.',
    ),
    ok: 'Use FreeTSA',
  );
  Future<void> configure(String name) async {
    if (agents.containsKey(name)) {
      final executable = resolved[name];
      await dialog(
        name,
        vertical([
          if (executable != null) SelectableText(executable),
          txt(
            'Install the official CLI and sign in from your own terminal. Origon does not collect your provider login.',
          ),
          SelectableText(
            logins[name]!,
            style: const TextStyle(fontFamily: 'Lilex', color: blue),
          ),
          hint(
            'Installed does not mean signed in. Usage follows your CLI account, including any configured API keys.',
          ),
        ]),
        ok: 'Check again',
        cancel: false,
      );
      detect();
      redraw();
      return;
    }
    if (name == 'Origon credits') {
      final host = TextEditingController(text: creditHost),
          token = TextEditingController(text: creditToken);
      if (!await dialog(
        'Connect to Origon credits',
        vertical([
          field(host, 'Gateway URL'),
          field(token, 'Access token', secret: true),
          hint(
            'For a pilot, use the token from your gateway administrator. The demo gateway does not call a model or charge money.',
          ),
        ]),
        ok: 'Check balance',
      ))
        return;
      final b = await creditCall(host.text.trim(), token.text.trim());
      creditHost = host.text.trim();
      creditToken = token.text.trim();
      creditModel = b['model'];
      creditLabel =
          '${b['balance']} credits · ${b['demo'] == true ? 'Demo' : creditModel}';
      redraw();
      return;
    }
    final m = TextEditingController(text: names[name]),
        k = TextEditingController(text: keys[name]);
    final confirm = await dialog(
      name,
      vertical([
        field(m, 'Model ID'),
        if (name != 'Ollama') field(k, 'API key', secret: true),
        hint(
          name == 'Ollama'
              ? 'Uses 127.0.0.1:11434. Choose an installed local model for offline use.'
              : 'Your key stays in memory until you lock or quit. The API may charge you.',
        ),
      ]),
      ok: 'Save for session',
      validate: () =>
          m.text.trim().isEmpty || name != 'Ollama' && k.text.trim().isEmpty
          ? 'Fill in the required fields.'
          : null,
    );
    if (confirm) {
      keys[name] = k.text.trim();
      names[name] = m.text.trim();
      redraw();
    }
  }

  Future<void> attach() async {
    final paths = await pickFiles(multi: true);
    if (paths.isEmpty) return;
    final session = vault.generation;
    busy = 'Hashing files';
    redraw();
    try {
      for (final path in paths) {
        final info = await fingerprintFile(path);
        vault.check(session);
        if (!files.any(
          (f) => f['name'] == info['name'] && f['digest'] == info['digest'],
        ))
          files.add(info);
      }
    } finally {
      busy = null;
      redraw();
    }
  }

  Future<void> copy(String s) async {
    await Clipboard.setData(ClipboardData(text: s));
    toast('Copied to clipboard.');
  }

  Future<void> copyArtifact(String value, String locator) async {
    if (!await writeMarkedClipboard(value, locator)) {
      await copy(value);
      return;
    }
    toast('Copied with Origon metadata.');
  }

  Future<void> pasteComparison() async {
    final generation = vault.generation;
    final value = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    demand(
      value != null && value.trim().isNotEmpty && value.length < 4000000,
      'Copy a smaller text sample first.',
    );
    final mark = await clipboardMark();
    vault.check(generation);
    source.text = value!;
    compareName = 'Clipboard';
    comparedText = value;
    fileLocator = mark;
    redraw();
  }

  Future<void> signContent() async {
    if (kind == 'Prompt' && body.text.trim().isEmpty) {
      toast('Write a prompt.');
      return;
    }
    if (body.text.trim().isEmpty && files.isEmpty) {
      toast('Add content or a file.');
      return;
    }
    if (!await ensure()) return;
    final copying = kind == 'Prompt';
    final tag = copying && promptMarks ? hex(rng(12)) : '';
    final content = markProse(body.text, tag);
    final metadata = projectMeta();
    final r = await vault.add(
      title: title.text.trim().isEmpty && copying
          ? lineOf(body.text, 72)
          : title.text,
      text: content,
      files: [...files, if (copying) textArtifact('prompt.txt', body.text)],
      license: license,
      notice: notice,
      type: copying ? 'copy' : 'note',
      provider: copying ? dest : '',
      request: content == body.text
          ? metadata
          : jsonEncode({
              if (metadata.isNotEmpty) ...jsonDecode(metadata) as Obj,
              'watermark': tag,
            }),
    );
    body.clear();
    title.clear();
    files.clear();

    nav('Record', record: r);

    if (copying) await copy(wire(r.events.first, r.pub));
  }

  Future<Signed> stampRecord(Signed r) async {
    busy = 'Verifying timestamp';
    redraw();
    try {
      final res = await timestamp(vault, r);
      if (viewing?.id == r.id) viewing = res;
      return res;
    } finally {
      busy = null;
      redraw();
    }
  }

  Future<void> importChat() async {
    final n = TextEditingController(), t = TextEditingController();
    if (!await dialog(
      'Import conversation',
      vertical([
        field(n, 'Title'),
        field(t, 'Paste transcript', lines: 7),
        hint(
          'This signs the import now. Original senders and dates are unverified.',
        ),
      ]),
      ok: 'Sign import',
      validate: () => t.text.trim().isEmpty ? 'Paste a transcript.' : null,
    ))
      return;
    if (await ensure())
      nav(
        'Record',
        record: await vault.add(title: n.text, text: t.text, type: 'import'),
      );
  }

  String effective(String name) => switch (name) {
    'OpenAI' => 'OpenAI API',
    'Anthropic' => 'Anthropic API',
    _ => name,
  };
  String projectName(Signed r) {
    try {
      return jsonDecode(r.first['requestID'])['project'] ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> submit({Signed? existing, bool retry = false}) async {
    if (sending) return;
    sending = true;
    redraw();
    try {
      await _submit(existing: existing, retry: retry);
    } finally {
      sending = false;
      redraw();
    }
  }

  Future<void> _submit({Signed? existing, required bool retry}) async {
    final msg = existing == null ? taskBody.text : reply.text;
    if (!retry && msg.trim().isEmpty) {
      toast('Write a message first.');
      return;
    }
    if (existing != null && jobs.containsKey(existing.id)) return;
    final name = effective(existing?.first['provider'] ?? agent);
    checkRoute(name, ollamaOnly);
    final local = agents.containsKey(name), credit = name == 'Origon credits';
    if (local && resolved[name] == null) {
      await configure(name);
      if (resolved[name] == null) return;
    }
    if (credit && creditToken.isEmpty) {
      await configure(name);
      if (creditToken.isEmpty) return;
    }
    if (!local && !credit && name != 'Ollama' && (keys[name] ?? '').isEmpty) {
      await configure(name);
      if ((keys[name] ?? '').isEmpty) return;
    }
    String cwd = '';
    bool edits = edit;
    if (local) {
      if (existing != null) {
        edits = existing.first['model'] == 'Agent defaults';
        cwd = dirs[existing.id] ?? '';
        if (cwd.isEmpty &&
            directory.isNotEmpty &&
            contextOf(existing.first)['scope'] == scope(directory))
          cwd = directory;
      } else {
        cwd = directory;
      }
      if (cwd.isEmpty) {
        cwd = await folder() ?? '';
        if (cwd.isEmpty) return;
      }
      cwd = Directory(cwd).resolveSymbolicLinksSync();
      if (existing != null) {
        final required = contextOf(existing.first)['scope'];
        demand(
          required == null || required == scope(cwd),
          'Choose the original project folder for this thread.',
        );
      }
      if (existing == null && directory.isEmpty) {
        await openProject(
          cwd,
          stay: true,
          initializeRepository: !asksToSkipGit(msg),
        );
        if (taskBody.text != msg) {
          toast(
            'This project already has a draft. Close the project to return to your original message.',
          );
          return;
        }
      }
      demand(
        await Directory(cwd).exists(),
        'Choose an accessible project folder.',
      );
    }
    final configured = credit
        ? creditModel
        : local
        ? (edits || name == 'Antigravity' ? 'Agent defaults' : 'Review')
        : names[name]!;
    final model = existing?.first['model'] ?? configured;
    if (credit)
      demand(
        model == creditModel,
        'This thread uses another credit model. Start a new chat.',
      );
    final sentRefs = Map<String, String>.of(attachments(existing?.id));
    final used = <Obj>[];
    final editing = local && model == 'Agent defaults';
    final canCommit =
        editing &&
        autoGit &&
        (!retry || contextOf(existing!.rows.last)['autoGit'] == true);
    var commit = canCommit && (retry || !asksToSkipGit(msg));
    final tag = !retry && promptMarks ? hex(rng(12)) : '';
    final outgoing = markProse(msg, tag);
    final input = retry
        ? existing!.rows.last['text'] as String
        : outgoing + pack(msg, existing, used: used).substring(msg.length);
    String packed() => retry || (!local && directory.isEmpty)
        ? input
        : withPractice(input, local: local, editing: editing, commit: commit);
    final original =
        existing?.rows.fold<int>(
          0,
          (n, e) => n + (e['text'] as String).length,
        ) ??
        0;
    final route = jsonEncode([
      name,
      model,
      cwd,
      resolved[name],
      budget,
      useMemory,
      for (final m in memoriesFor(existing, msg)) m.hash,
      autoTime,
      promptMarks,
      ollamaOnly,
    ]);
    final mayRemember =
        local &&
        model == 'Review' &&
        !retry &&
        attachments(existing?.id).isEmpty;
    var rememberChat = false;
    final allowed =
        (mayRemember && existing != null && approved[existing.id] == route) ||
        await dialog(
          retry ? 'Retry with $name?' : 'Send to $name?',
          StatefulBuilder(
            builder: (_, updateCommit) => vertical([
              if (local) ...[
                SelectableText(cwd),
                hint(
                  'Origon signs changed source files and adds an ID to file metadata where supported.',
                ),
                txt(
                  model == 'Agent defaults'
                      ? 'This agent can read and edit files and run tools with its configured permissions.'
                      : 'Review mode requested. The agent can read files. Its settings and project instructions still apply.',
                ),
                if (canCommit)
                  CheckboxListTile(
                    title: txt('Save checked changes to Git', size: 14),
                    value: commit,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (v) => updateCommit(() => commit = v == true),
                  ),
              ],
              if (credit) txt('$creditLabel\n$creditHost'),
              if (!local && !credit) txt(model),
              hint(
                'Shares the signed message, marked footer, public key and included context. ${credit ? 'Uses Origon credits.' : 'Your provider may charge for usage.'}',
              ),
              if (outgoing != msg ||
                  (retry &&
                      contextOf(existing!.rows.last)['watermark'] != null))
                hint(
                  'Includes an invisible Origon mark. It may affect token usage.',
                ),
              if (autoTime)
                hint('FreeTSA receives hashes and your IP address.'),
              if (!retry && input.contains('[Memory · '))
                hint(
                  'Includes saved project memory. See Review input for details.',
                ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: txt('Review input · ${packed().length} characters'),
                children: [
                  if (local) hint(resolved[name]!),
                  SelectableText(packed()),
                ],
              ),
              if (mayRemember)
                StatefulBuilder(
                  builder: (_, update) => CheckboxListTile(
                    title: txt(
                      'Skip confirmation for follow-ups in this chat',
                      size: 14,
                    ),
                    subtitle: hint('Until the vault locks or you quit.'),
                    value: rememberChat,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (v) => update(() => rememberChat = v == true),
                  ),
                ),
            ]),
          ),
          ok: retry ? 'Retry' : 'Send',
        );
    if (!allowed || !await ensure()) return;
    final token = vault.generation;
    final id = existing?.id;
    final String contextId = jsonEncode({
      if (existing != null)
        ...(contextOf(existing.first)
          ..remove('references')
          ..remove('watermark'))
      else if (directory.isNotEmpty) ...{
        'project': path.basename(directory),
        'scope': scope(directory),
      },
      if (local) 'commit': await gitHead(cwd),
      if (local) 'autoGit': commit,
      if (outgoing != msg) 'watermark': tag,
      'packed': true,
      if (used.isNotEmpty) 'references': used,
      'budget': budget,
      'historyChars': original,
    });
    vault.check(token);

    final r = retry
        ? existing!
        : await vault.add(
            text: packed(),
            files: [textArtifact('prompt.txt', msg)],
            title: taskTitle.text.isEmpty ? lineOf(msg, 72) : taskTitle.text,
            license: license,
            notice: notice,
            type: 'prompt',
            previous: existing,
            provider: name,
            model: model,
            request: contextId,
          );
    if (existing == null && taskBody.text == msg) {
      taskBody.clear();
      taskTitle.clear();
    }
    if (rememberChat) approved[r.id] = route;
    if (id != null && !retry) {
      if (replyId == id && reply.text == msg) reply.clear();
      if (replyId != id && readLocal(slotFor(id))['text'] == msg)
        saveLocal(slotFor(id), {});
    }
    if (!retry) {
      final context = attachments(id);
      context.removeWhere((key, value) => sentRefs[key] == value);
      persistContext(id);
    }
    dirs[r.id] = cwd;
    errors.remove(r.id);
    final job = Job(name, cwd, editing);
    jobs[r.id] = job;
    if (page == 'Project' && wideDock) {
      selectReply(r.id);
      dockId = r.id;
      location(id: r.id);
    } else if (id == null || viewing?.id == id) {
      nav('Record', record: r);
    }
    redraw();
    unawaited(runJob(r, job, token, commit));
  }

  Future<void> runJob(Signed initial, Job job, int token, bool commit) async {
    final r = initial;
    final name = job.agent;
    FileBaseline? baseline;
    var saved = false;
    var started = false;
    Future<List<Obj>> changes() async {
      if (baseline == null) return [];
      try {
        return await observedFiles(job.folder, baseline);
      } on Exception {
        if (token == vault.generation)
          toast(
            'File comparison failed. Check the project and sign a version.',
          );
        return [];
      }
    }

    Future<void> attach(Signed record, int count) async {
      if (count == 0) return;
      final applied = await attachFileMarks(job.folder, record);
      if (token == vault.generation && applied < count)
        toast(
          'Signed $count files. ${count - applied} stored in the vault only.',
        );
    }

    try {
      vault.check(token);
      if (job.canceled) throw const Notice('Run stopped.');
      checkRoute(name, ollamaOnly);
      job.status = 'Waiting for $name';
      redraw();
      String text = '', req = '', res = '';
      if (agents.containsKey(name)) {
        if (job.folder.isNotEmpty) {
          job.status = 'Checking project files';
          redraw();
          try {
            baseline = await beforeAgent(job.folder);
          } on Exception {
            if (token == vault.generation)
              toast(
                'File tracking unavailable for this run. Check project limits.',
              );
          }
          vault.check(token);
          demand(!job.canceled, 'Run stopped.');
        }
        GitTask? task;
        if (commit && autoGit) {
          try {
            task = await GitTask.start(job.folder);
          } catch (e) {
            res =
                'Uncommitted · ${e is Notice ? e.text : 'Check the working tree.'}';
          }
        }
        vault.check(token);
        job.status = 'Waiting for $name';
        redraw();
        started = true;
        text = await localRun(resolved[name]!, asContext(r), job);
        vault.check(token);
        demand(!job.canceled, 'Run stopped.');
        if (task != null) {
          job.status = 'Checking changes';
          redraw();
          res = await task.finish(
            response: text,
            event: r.hash,
            active: () =>
                mounted &&
                autoGit &&
                !job.canceled &&
                vault.generation == token,
          );
        } else if (res.isEmpty) {
          res = await gitHead(job.folder);
        }
        if (job.edit &&
            contextOf(r.rows.last)['autoGit'] == true &&
            ChangeReport.parse(text) != null)
          req = jsonEncode({
            'gitReport': true,
            'changes': await gitSummary(job.folder, res),
          });
      } else if (name == 'Origon credits') {
        final answer = await creditCall(
          creditHost,
          creditToken,
          record: r,
          job: job,
        );
        text = answer['text'];
        req = answer['id'];
        res =
            '${answer['charged']} credits · ${answer['input']} in / ${answer['output']} out';
        creditLabel =
            '${answer['balance']} credits · ${answer['demo'] == true ? 'Demo' : creditModel}';
      } else {
        (text, req, res) = await remote(
          r,
          job,
          keys[name] ?? '',
          ollamaOnly: ollamaOnly,
        );
      }
      vault.check(token);
      demand(!job.canceled, 'Run stopped.');
      final files = await changes();
      vault.check(token);
      demand(!job.canceled, 'Run stopped.');
      final result = await vault.add(
        text: text,
        type: 'answer',
        files: files,
        previous: r,
        request: req,
        response: res,
      );
      saved = true;
      await attach(result, files.length);
      vault.check(token);
      if (agents.containsKey(name) &&
          (job.edit || files.isNotEmpty) &&
          job.folder.isNotEmpty) {
        await autoVersion(job.folder, 'agent', result);
        vault.check(token);
      }
      if (viewing?.id == r.id) {
        viewing = vault.entries.firstWhere(
          (e) => e.id == r.id,
          orElse: () => result,
        );
      } else {
        if (page != 'Project' || dockId != result.id)
          toast('Completed · ${result.title}');
      }
    } catch (e) {
      if (token == vault.generation)
        errors[r.id] = job.canceled ? 'Run stopped.' : error(e);
      if (started && !saved && token == vault.generation && baseline != null) {
        try {
          final files = await changes();
          vault.check(token);
          if (files.isNotEmpty) {
            final record = await vault.add(
              title: 'Files after interrupted run · ${r.title}',
              text: 'Changes observed during an interrupted $name session.',
              files: files,
              request: jsonEncode({
                'scope': scope(job.folder),
                'promptEvent': r.hash,
              }),
              response: r.hash,
            );
            await attach(record, files.length);
          }
        } on Exception {
          if (token == vault.generation)
            toast(
              'Could not record interrupted changes. Sign the project after reviewing the files.',
            );
        }
      }
    } finally {
      if (jobs[r.id] == job) jobs.remove(r.id);
      redraw();
    }
  }

  String watchHandle = '';
  DateTime? nextTry;
  final pasted = TextEditingController();
  String compareName = 'Pasted text';
  String? fileLocator, comparedText;
  Future<void> scanNow({bool scheduled = false, bool stackOnly = false}) async {
    if (scanning ||
        scheduled && nextTry != null && DateTime.now().isBefore(nextTry!))
      return;
    final user = stackOnly ? handle.text.trim() : watchHandle;
    if (!await ensure()) return;
    final gen = vault.generation;
    scanning = true;
    redraw();
    try {
      final result = stackOnly
          ? await stackLookup(user)
          : await scan(vault.entries, user);
      vault.check(gen);
      final record = await saveReport(
        stackOnly ? 'The Stack' : 'Publication scan',
        result,
      );
      if (!stackOnly) {
        lastScan = DateTime.now();
        saveSchedule();
      }
      if (!scheduled && page == 'Monitor')
        nav('Record', record: record);
      else {
        toast('Saved ${record.title} in your vault.');
      }
    } catch (e) {
      if (scheduled) nextTry = DateTime.now().add(const Duration(hours: 12));
      toast(error(e));
    } finally {
      scanning = false;
      redraw();
    }
  }

  Future<Signed> saveReport(String name, String content, {List<Obj>? hits}) =>
      vault.add(
        request: hits == null
            ? ''
            : jsonEncode({
                'comparison': hits.take(50).toList(),
                'total': hits.length,
              }),
        title: '$name · ${pretty(now())}',
        license: 'Monitoring report',
        notice: 'For review only. Matches require independent verification.',
        text: content,
      );
  Future<void> schedule(bool enable) async {
    if (enable) {
      final u = handle.text.trim();
      if (u.isNotEmpty)
        demand(
          RegExp(r'^[A-Za-z0-9][A-Za-z0-9-]{0,38}$').hasMatch(u),
          'Enter a GitHub username or clear the field.',
        );
      if (!await dialog(
        'Enable weekly reports?',
        txt(
          'Origon checks the latest publications when the vault is open. ${u.isEmpty ? 'No GitHub lookup is included.' : 'The handle $u will be saved in local preferences and sent to Hugging Face each week.'} Reports are signed locally.',
        ),
        ok: 'Enable',
      ))
        return;
      if (!await ensure()) return;
      watchHandle = u;
      lastScan = DateTime(2001);
      nextTry = null;
    } else {
      watchHandle = '';
    }
    weekly = enable;
    saveSchedule();
    redraw();
    if (enable) await scanNow(scheduled: true);
  }

  Future<void> compare() async {
    if (vault.entries.every(isReport)) {
      toast('Sign content to compare first.');
      return;
    }
    demand(source.text.trim().isNotEmpty, 'Choose a file or paste text.');
    final token = vault.generation,
        records = vault.entries,
        doc = <Obj>[
          {
            'title': compareName,
            'text': source.text,
            if (fileLocator != null) 'fileMark': fileLocator,
          },
        ];
    busy = 'Comparing locally';
    redraw();
    try {
      final (result, hits) = await Isolate.run(
        () => compareSample(records, doc),
      );
      vault.check(token);
      nav(
        'Record',
        record: await saveReport('Local comparison', result, hits: hits),
      );
    } finally {
      busy = null;
      redraw();
    }
  }

  Future<void> verifyFile() async {
    final generation = vault.generation;
    final selected = (await pickFiles()).firstOrNull;
    if (selected == null || !mounted || locked) return;
    final file = File(selected);
    demand(await file.length() < 64000000, 'Choose a smaller JSON file.');
    final Obj obj = jsonDecode(await file.readAsString());
    if (obj.containsKey('payload')) {
      if (jsonDecode(obj['payload'])['format'] == projectFormat) {
        final cert = vault.cert;
        busy = 'Checking signatures';
        redraw();
        try {
          final proof = await Isolate.run(() => ProjectProof(obj, cert));
          if (!mounted || locked || generation != vault.generation) return;
          publicProof = proof;
          nav('Proof');
        } finally {
          busy = null;
          redraw();
        }
        return;
      }
      await verified(inspectReceipt(obj, vault.cert));
      return;
    }
    final r = Signed(obj, vault.cert);
    nav('Record', record: r, outside: true);
  }

  Future<void> verified(Obj obj) async {
    final match = vault.entries
        .where(
          (r) =>
              r.pub == obj['publicKey'] &&
              r.events.any(
                (e) =>
                    obj['head'] == e['hash'] ||
                    obj['marker'] == marker(e) &&
                        e.containsKey('promptSignature'),
              ),
        )
        .firstOrNull;
    await dialog(
      'Valid signature',
      vertical([
        label(
          obj['head'] != null
              ? 'Receipt · ${obj['events']} events'
              : 'Signed prompt',
        ),
        SelectableText(obj['head'] ?? obj['marker']),
        if (obj['verifiedTime'] != null)
          txt('FreeTSA · ${obj['verifiedTime']}'),
        label('Ed25519 public key'),
        SelectableText(obj['publicKey']),
        if (match != null)
          txt('Found in your vault · ${match.title}', color: green),
        hint(
          'Compare the key with a trusted copy. The signature alone does not identify a person.',
        ),
      ]),
      cancel: false,
      ok: 'Done',
    );
  }

  Future<void> export(Signed r, String mode) async {
    final name = 'Origon-${r.hash.substring(0, 12)}';
    final content = switch (mode) {
      'Receipt' => jsonEncode(vault.receipt(r)),
      'Full record' => jsonEncode(r.raw),
      _ => reportHtml(r),
    };
    final ext = mode == 'Reading copy'
        ? 'html'
        : mode == 'Receipt'
        ? 'receipt.json'
        : 'json';
    if (await saveAs('$name.$ext', utf8.encode(content), vault.file))
      toast('Exported $mode.');
  }

  Future<void> checkFile(Obj f) async {
    final file = (await pickFiles()).firstOrNull;
    if (file == null) return;
    final test = await fingerprintFile(file);
    final ok = test['digest'] == f['digest'];
    await dialog(
      ok ? 'File matches' : 'Different contents',
      vertical([
        txt(test['name']),
        hint('SHA-256'),
        SelectableText(test['digest']),
      ]),
      ok: 'Done',
      cancel: false,
    );
  }

  Future<void> remove(Signed r) async {
    if (!await dialog(
      r.chat ? 'Delete this chat?' : 'Delete this record?',
      txt(
        'This removes “${r.title}” from your local vault. Backups, exports and provider copies are unaffected.',
      ),
      ok: 'Delete',
    ))
      return;
    await vault.remove(r);
    if (dockId == r.id) dockId = null;
    approved.remove(r.id);
    dirs.remove(r.id);
    errors.remove(r.id);
    if (replyId == r.id) selectReply(null);
    replyContexts.remove(r.id);
    saveLocal(slotFor(r.id), {});
    saveLocal('context:${slotFor(r.id)}', {});
    timeQueue.removeWhere((key, value) => value == r.id);
    saveLocal('timestamp-queue', timeQueue);
    if (page == 'Project') {
      redraw();
      return;
    }
    nav(r.chat ? 'Workspace' : 'Vault');
  }

  Widget badge(String title, IconData icon, {Color color = blue}) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      Icon(icon, size: 16, color: color),
      Flexible(
        child: txt(
          title,
          max: 1,
          color: color,
          size: 12.5,
          weight: FontWeight.w600,
        ),
      ),
    ],
  );
  Widget seal([Signed? r]) {
    final code =
        r?.hash ??
        (vault.unlocked ? sha256.convert(b64(vault.pub)).toString() : '');
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xff413b55)),
        gradient: const LinearGradient(
          colors: [Color(0xff332f46), Color(0xff2e2d3b), Color(0xff242739)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: vertical([
        Padding(
          padding: const EdgeInsets.fromLTRB(15, 15, 15, 0),
          child: horizontal([
            Expanded(
              child: badge(
                r == null ? 'Signing key' : 'Signature valid',
                K.fingerprint,
              ),
            ),
            txt('Ed25519', size: 11, color: blue, mono: true),
          ]),
        ),
        Center(
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.square(narrow ? 155 : 204),
              painter: Mark(code),
            ),
          ),
        ),
        const Divider(color: Color(0x22626bdf)),
        Padding(
          padding: const EdgeInsets.fromLTRB(15, 0, 15, 15),
          child: horizontal([
            const Icon(K.person_outline, size: 17, color: blue),
            Expanded(
              child: txt(
                r?.first['owner'] ??
                    (vault.unlocked ? vault.owner : 'Local signature'),
                max: 1,
                color: blue,
                size: 13,
              ),
            ),
            const Icon(K.verified_user_outlined, size: 16, color: blue),
          ]),
        ),
      ], gap: 12),
    );
  }

  Widget heading(String name, [Widget? trailing]) => horizontal([
    Expanded(child: txt(name, weight: FontWeight.w700, size: 18, max: 1)),
    ?trailing,
  ]);
  Widget linkRow(
    String name,
    String sub,
    IconData icon,
    VoidCallback? tap, {
    Widget? trailing,
  }) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: tap,
      borderRadius: BorderRadius.circular(9),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 3),
        child: horizontal([
          Icon(icon, size: 19, color: soft),
          Expanded(
            child: vertical([
              label(name),
              if (sub.isNotEmpty) txt(sub, color: soft, size: 12, max: 2),
            ], gap: 1),
          ),
          trailing ?? const Icon(K.chevron_right, size: 18, color: soft),
        ]),
      ),
    ),
  );
  bool get narrow =>
      MediaQuery.sizeOf(context).width - (sideOpen ? sideSize : 0) < 910;
  Widget options() {
    return vertical([
      linkRow(
        'Usage notice',
        license,
        K.description_outlined,
        () => guard(usage),
      ),
      const Divider(),
      timeControl(),
    ], gap: 0);
  }

  Widget split(Widget left, Widget right) {
    if (narrow) return vertical([left, right], gap: 20);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 25,
      children: [
        Expanded(child: left),
        SizedBox(width: 265, child: right),
      ],
    );
  }

  Widget flow(List<Widget> children) => Wrap(
    spacing: 9,
    runSpacing: 9,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: children,
  );
  Widget editor() {
    final prompt = kind == 'Prompt';
    final input = body;
    return box(
      vertical([
        TextField(
          controller: title,
          maxLength: 200,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          decoration: const InputDecoration.collapsed(
            hintText: 'Title (optional)',
          ).copyWith(counterText: ''),
        ),
        const Divider(),
        TextField(
          controller: input,
          minLines: narrow ? 5 : 13,
          maxLines: 17,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontSize: 15, height: 1.6),
          decoration: InputDecoration.collapsed(
            hintText: prompt
                ? 'Write the prompt you want to sign…'
                : 'Write or paste text, code or a conversation…',
          ),
        ),
        for (final f in files)
          horizontal([
            const Icon(K.insert_drive_file_outlined, color: soft, size: 18),
            Expanded(child: txt(f['name'], max: 1)),
            hint("${f['bytes']} B"),
            iconButton(
              'Remove file',
              K.close,
              () => setState(() => files.remove(f)),
            ),
          ]),
        const Divider(),
        horizontal([
          Expanded(
            child: prompt
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: select(
                      dest,
                      ['OpenAI', 'Anthropic', 'Google', 'Other'],
                      (v) => setState(() => dest = v),
                      title: 'Destination',
                      icon: K.alternate_email,
                    ),
                  )
                : Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => guard(attach),
                      icon: const Icon(K.attach_file, size: 17),
                      label: const Text('Add files'),
                    ),
                  ),
          ),
          ValueListenableBuilder(
            valueListenable: input,
            builder: (_, v, _) => hint('${v.text.length} characters'),
          ),
        ]),
      ], gap: 17),
      pad: 21,
    );
  }

  String myAgent = 'Codex', api = 'OpenAI API';
  void switchAccess(String v) {
    access = v;
    agent = v == 'My subscription'
        ? myAgent
        : v == 'Origon credits'
        ? v
        : api;
    if (v == 'My subscription' &&
        !resolved.containsKey(agent) &&
        resolved.isNotEmpty)
      agent = resolved.keys.first;
    edit = false;
    redraw();
  }

  Widget compose() {
    final prompt = kind == 'Prompt';
    final go = action(
      prompt ? 'Sign and copy' : 'Sign and save',
      K.fingerprint,
      () => guard(signContent),
      primary: true,
    );
    return vertical([
      heading(
        'Sign work',
        pill(['Content', 'Prompt'], kind, (v) {
          if (files.isNotEmpty && v == 'Prompt') {
            toast('Save or remove attached files first.');
            return;
          }
          setState(() => kind = v);
        }),
      ),
      split(
        vertical([
          editor(),
          hint(
            prompt
                ? 'Copies a visible fingerprint, notice and signature with your prompt.'
                : 'File contents stay on disk. Origon signs their names, sizes and SHA-256 hashes.',
          ),
        ]),
        vertical([if (!narrow) seal(), options(), go], gap: 16),
      ),
    ], gap: 24);
  }

  Widget comparisonView(Signed r) {
    final meta = contextOf(r.first);
    final hits = (meta['comparison'] as List).whereType<Obj>().toList();
    final originals = <String, (Signed, int)>{
      for (final record in vault.entries)
        for (final (i, event) in record.events.indexed)
          event['hash']: (record, i),
    };
    Widget item(Obj hit) {
      final original = originals[hit['hash']];
      final rank = hit['rank'];
      final kind = switch (rank) {
        0 => 'Exact match',
        1 => 'Similar code',
        2 => 'Watermark',
        _ => 'Shared passage',
      };
      final note = (hit['detail'] ?? '')
          .toString()
          .replaceFirst('Similar code · ', '')
          .replaceFirst('Exact SHA-256 match · ', '');
      return box(
        vertical([
          horizontal([
            Expanded(
              child: badge(
                kind,
                rank == 0 ? K.verified_outlined : K.fingerprint,
                color: rank == 0 ? green : blue,
              ),
            ),
            if (original != null)
              hint(pretty(original.$1.rows[original.$2]['date'])),
          ]),
          label((hit['title'] ?? '').toString()),
          txt(note, color: soft, size: 13),
          if (original == null)
            hint('The original is no longer in this vault.')
          else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(K.book, size: 16),
                label: const Text('View original'),
                onPressed: () {
                  final (record, i) = original;
                  dialog(
                    record.title,
                    vertical([
                      if (record.rows[i]['type'] == 'answer' && i > 0) ...[
                        label('Prompt'),
                        SelectableText(messageBody(record.rows[i - 1])),
                        const Divider(),
                        label(record.first['provider']),
                      ],
                      if (isVersion(record)) ...[
                        hint(
                          'This version stores file fingerprints. Check the original files in the project.',
                        ),
                        SelectableText(
                          'Project root · ${contextOf(record.first)['root']}',
                        ),
                      ] else
                        SelectableText(messageBody(record.rows[i])),
                      hint('Signed event'),
                      SelectableText(hit['hash']),
                    ]),
                    ok: 'Done',
                    cancel: false,
                  );
                },
              ),
            ),
        ], gap: 8),
      );
    }

    return vertical([
      if (hits.isEmpty)
        label('No matches within the scan limits')
      else
        label(
          '${meta['total']} ${meta['total'] == 1 ? 'record' : 'records'} to review',
        ),
      hint(
        'An exact match confirms the same content. Similarities and watermarks need review.',
      ),
      for (final hit in hits.take(10)) item(hit),
      if (hits.length > 10)
        ExpansionTile(
          title: label('More matches'),
          children: [for (final hit in hits.skip(10)) item(hit)],
        ),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: label('Full comparison'),
        children: [entry(r, 0, r.first, false)],
      ),
    ]);
  }

  Widget recordView(Signed r) {
    final job = jobs[r.id], own = vault.pub == r.pub;
    final project = projectName(r);
    final fromHere =
        directory.isNotEmpty && contextOf(r.first)['scope'] == scope(directory);
    return vertical([
      horizontal([
        iconButton('Vault', K.arrow_back, () => nav('Vault')),
        Expanded(
          child: txt(r.title, size: 18, weight: FontWeight.w700, max: 2),
        ),
        PopupMenuButton<String>(
          tooltip: 'Export',
          onSelected: (mode) => guard(() => export(r, mode)),
          itemBuilder: (_) => [
            if (own)
              const PopupMenuItem(
                value: 'Receipt',
                child: Text('Receipt · no content'),
              ),
            const PopupMenuItem(
              value: 'Full record',
              child: Text('Signed JSON · full content'),
            ),
            const PopupMenuItem(
              value: 'Reading copy',
              child: Text('Reading copy · HTML'),
            ),
          ],
          child: badge('Export', K.ios_share_outlined),
        ),
      ]),
      flow([
        badge(
          external ? 'Valid external signature' : 'Signed locally',
          K.verified_outlined,
          color: green,
        ),
        if (project.isNotEmpty) txt(project, color: soft),
        if (r.first['provider'] != '') label(r.first['provider']),
        if (r.first['model'] != '') hint(r.first['model']),
        hint(pretty(r.first['date'])),
      ]),
      if (external && own && vault.unlocked)
        Align(
          alignment: Alignment.centerLeft,
          child: action(
            'Import into vault',
            K.archive_outlined,
            () => guard(() async {
              await vault.keep(r, importing: true);
              nav('Record', record: r);
            }),
          ),
        ),
      if (external)
        hint(
          'Check the public key against a trusted copy before relying on the signing name.',
        ),
      if (!external && isReport(r) && contextOf(r.first)['comparison'] is List)
        comparisonView(r)
      else
        for (final (i, row) in r.rows.indexed) entry(r, i, row, fromHere),
      const Divider(),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        leading: const Icon(K.fingerprint, color: blue),
        title: label('Signature details'),
        subtitle: hint('${r.first['owner']} · ${r.rows.length} events'),
        children: [
          vertical([
            label('Public key'),
            SelectableText(r.pub),
            label('Latest event · SHA-256'),
            SelectableText(r.hash),
            label(r.first['license']),
            SelectableText(r.first['notice']),
            if (r.dates.isNotEmpty)
              txt(
                '${r.dates.length} verified FreeTSA timestamps',
                color: green,
              ),
            if (!external && job == null)
              flow([
                if (timeQueue.containsKey(r.hash))
                  hint(
                    stampDelayed
                        ? 'Timestamp pending. Origon will retry.'
                        : 'Requesting timestamp…',
                  )
                else if (!r.dates.containsKey(r.hash))
                  action(
                    'Timestamp latest event',
                    K.schedule,
                    () => guard(() async {
                      if (await stampConsent()) await stampRecord(r);
                    }),
                  ),
                TextButton(
                  onPressed: () => guard(() => remove(r)),
                  child: const Text('Delete record'),
                ),
              ]),
          ]),
        ],
      ),
    ], gap: 17);
  }

  Widget entry(Signed r, int i, Obj row, bool here) {
    final e = r.events[i], prompt = e['promptSignature'] != null;
    final answer = row['type'] == 'answer', text = row['text'] as String;
    final name = switch (row['type']) {
      'copy' || 'prompt' => 'You',
      'answer' => row['provider'] as String,
      'import' => 'Imported transcript',
      _ => isReport(r) ? 'Monitoring report' : 'Signed content',
    };
    final excerpt = prompt || answer ? messageBody(row) : text;
    final readable = prompt && contextOf(row)['watermark'] != null
        ? unmark(text)
        : text;
    return box(
      vertical([
        horizontal([
          Expanded(child: label(name)),
          hint(pretty(row['date'])),
          if (answer && here)
            iconButton(
              'Save to project memory',
              K.push_pin_outlined,
              () => guard(() => remember(text: excerpt, key: r.title)),
            ),
          iconButton(
            prompt ? 'Copy signed prompt' : 'Copy text',
            K.copy_outlined,
            () => copy(wire(e, r.pub)),
          ),
        ]),
        if (excerpt.isNotEmpty)
          SelectableText(
            excerpt,
            style: const TextStyle(fontSize: 14.5, height: 1.55),
          ),
        if (excerpt != readable)
          ExpansionTile(
            title: label(answer ? 'Agent change report' : 'Included context'),
            children: [
              SelectableText(
                readable.startsWith(excerpt)
                    ? readable.substring(excerpt.length)
                    : readable,
              ),
            ],
          ),
        for (final file in row['files'])
          linkRow(
            file['name'],
            '${file['bytes']} bytes · Check file',
            K.attach_file,
            () => guard(() => checkFile(file)),
          ),
        if (prompt)
          SelectableText(
            marker(e),
            style: const TextStyle(
              fontSize: 12,
              color: blue,
              fontFamily: 'Lilex',
            ),
          ),
        if (answer && row['responseID'] != '')
          SelectableText(
            row['responseID'],
            style: const TextStyle(fontSize: 12, color: soft),
          ),
        if (contextOf(row)['commit']?.toString().isNotEmpty == true)
          hint('Git HEAD · ${contextOf(row)['commit']}'),
        if (r.dates[e['hash']] != null)
          txt('FreeTSA · ${r.dates[e['hash']]}', size: 12, color: green),
      ], gap: 9),
      bg: prompt ? tint : paper,
    );
  }

  Widget archive() {
    final visibleSeries = <String>{};
    final items = vault.entries
        .where(
          (r) =>
              search.isEmpty ||
              r.rows.any(
                (row) =>
                    '${r.title} ${row['text']} ${row['provider']} ${projectName(r)}'
                        .toLowerCase()
                        .contains(search),
              ) ||
              r.events.any((e) => marker(e).toLowerCase().contains(search)),
        )
        .where(
          (r) =>
              !isVersion(r) || visibleSeries.add(contextOf(r.first)['series']),
        )
        .toList();
    return vertical([
      heading(
        'Vault',
        action('Import chat', K.add_comment_outlined, () => guard(importChat)),
      ),
      TextField(
        controller: query,
        onChanged: (v) => setState(() => search = v.toLowerCase()),
        decoration: const InputDecoration(
          hintText: 'Search records, providers or fingerprints',
          prefixIcon: Icon(K.search),
        ),
      ),
      if (items.isEmpty)
        hint(
          search.isEmpty
              ? 'Signed chats, files and reports will appear here.'
              : 'No matching records.',
        ),
      for (final r in items) recordLink(r),
    ]);
  }

  Widget recordLink(Signed r) => isVersion(r) && r.privateIndex != null
      ? linkRow(
          '${projectName(r)} · Project signatures',
          'Version ${contextOf(r.first)['number']} · ${pretty(r.first['date'])}',
          K.fingerprint,
          () => nav('Signatures', record: r),
        )
      : linkRow(
          r.title,
          [
            if (projectName(r).isNotEmpty) projectName(r),
            if (r.first['provider'] != '') r.first['provider'],
            pretty(r.first['date']),
          ].join(' · '),
          isReport(r)
              ? K.radar
              : r.chat
              ? K.chat_bubble_outline
              : K.description_outlined,
          () => nav('Record', record: r),
        );
  Widget monitor() {
    return vertical([
      heading('Monitor', ifBusy()),
      Align(
        alignment: Alignment.centerLeft,
        child: pill(
          ['Publications', 'The Stack', 'Compare'],
          monitorTab,
          (s) => setState(() => monitorTab = s),
        ),
      ),
      if (monitorTab == 'Compare') ...[
        field(source, 'Paste code, a prompt or published text', lines: 8),
        flow([
          action('Paste', K.copy_outlined, () => guard(pasteComparison)),
          action(
            'Choose text or PDF',
            K.folder_open,
            () => guard(() async {
              final token = vault.generation;
              final file = (await pickFiles()).firstOrNull;
              if (file == null) return;
              final value = await textFile(file);
              vault.check(token);
              source.text = value;
              compareName = path.basename(file);
              comparedText = source.text;
              fileLocator = readFileMark(file);
              redraw();
            }),
          ),
          action(
            'Compare locally',
            K.compare_arrows,
            () => guard(compare),
            primary: true,
          ),
        ]),
        hint(
          'Checks signed records for exact matches, watermarks, similar code and shared passages. Runs on this device.',
        ),
      ] else if (monitorTab == 'The Stack') ...[
        label('The Stack v3'),
        field(handle, 'Public GitHub user or organization'),
        hint(
          'Sends this handle to Hugging Face. Dataset inclusion cannot tell you which models trained on the code.',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: action(
            'Check repositories',
            K.search,
            scanning ? null : () => guard(() => scanNow(stackOnly: true)),
            primary: true,
          ),
        ),
      ] else ...[
        label('OpenAI News and Anthropic Research'),
        txt(
          'Fetch up to five articles from each source. Origon compares the text locally with signed records across your vault.',
          color: soft,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: action(
            'Scan publications',
            K.radar,
            scanning ? null : () => guard(() => scanNow()),
            primary: true,
          ),
        ),
        const Divider(),
        if (!weekly) field(handle, 'Optional GitHub handle for weekly checks'),
        linkRow(
          'Weekly reports',
          weekly
              ? 'When unlocked${watchHandle.isEmpty ? '' : ' · The Stack for $watchHandle'}'
              : 'Runs while Origon is open and unlocked.',
          K.calendar_month_outlined,
          null,
          trailing: Switch(
            value: weekly,
            onChanged: scanning ? null : (v) => guard(() => schedule(v)),
          ),
        ),
      ],
      if (vault.entries.any(isReport)) ...[
        const Divider(),
        label('Saved reports'),
        for (final r in vault.entries.where(isReport).take(15)) recordLink(r),
      ],
    ]);
  }

  Widget? ifBusy() => scanning
      ? const SizedBox.square(
          dimension: 19,
          child: CircularProgressIndicator(strokeWidth: 2),
        )
      : null;
  Widget verifyView() => vertical([
    heading('Verify'),
    linkRow(
      'Open certificate, signed JSON or receipt',
      'Verify signatures and any attached timestamps',
      K.upload_file_outlined,
      () => guard(verifyFile),
    ),
    const Divider(),
    field(pasted, 'Signed prompt with its original footer', lines: 10),
    Align(
      alignment: Alignment.centerLeft,
      child: action(
        'Verify prompt',
        K.verified_outlined,
        () => guard(() => verified(inspectPrompt(pasted.text))),
        primary: true,
      ),
    ),
  ]);
  Widget settings() => vertical([
    heading('Settings'),
    sizeControl(),
    timeControl(),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: label('Ollama only'),
      subtitle: hint(
        'Block other chat providers. Use a trusted local server with Ollama cloud disabled. Timestamps and Monitor stay separate.',
      ),
      value: ollamaOnly,
      onChanged: (v) {
        if (sending || jobs.isNotEmpty) {
          toast('Finish active runs before changing providers.');
          return;
        }
        ollamaOnly = v;
        approved.clear();
        if (v) {
          api = 'Ollama';
          switchAccess('API key');
        }
        prefChange();
      },
    ),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: label('Repeat marks in prose'),
      subtitle: hint(
        'Every prompt has a marked footer. Extra marks within plain text can affect token usage.',
      ),
      value: promptMarks,
      onChanged: (v) {
        promptMarks = v;
        approved.clear();
        prefChange();
      },
    ),
    SwitchListTile(
      value: autoGit,
      contentPadding: EdgeInsets.zero,
      title: label('Automatic Git'),
      subtitle: hint(
        'Initialize new projects and commit editor saves and agent changes locally.',
      ),
      onChanged: (v) {
        autoGit = v;
        prefChange();
        if (v && directory.isNotEmpty) guard(() => prepareGit(directory));
      },
    ),
    SwitchListTile(
      value: useMemory,
      contentPadding: EdgeInsets.zero,
      title: label('Use project memory'),
      subtitle: hint(
        'Include relevant saved decisions in this project’s chats.',
      ),
      onChanged: (v) {
        useMemory = v;
        prefChange();
      },
    ),
    const Divider(),
    if (vault.unlocked) ...[
      label(vault.owner),
      SelectableText(vault.pub),
      hint('Ed25519 public key · 15-minute idle lock'),
      linkRow(
        'Back up encrypted vault',
        vault.file.path,
        K.lock_outline,
        () => guard(() async {
          if (await saveAs(
            'Backup.origon',
            await vault.file.readAsBytes(),
            vault.file,
          ))
            toast('Backup saved.');
        }),
      ),
    ] else ...[
      linkRow(
        'Create vault',
        'Local signing key and encrypted history',
        K.add,
        () => guard(() async {
          await ensure();
        }),
      ),
      linkRow(
        'Restore vault',
        'Open an encrypted backup',
        K.restore,
        () => guard(restore),
      ),
    ],
    const Divider(),
    label('Connections'),
    for (final entry in agents.keys)
      linkRow(
        entry,
        resolved[entry] ?? 'CLI not detected',
        K.terminal,
        () => guard(() => configure(entry)),
      ),
    linkRow(
      'Origon credits',
      creditLabel,
      K.toll,
      () => guard(() => configure('Origon credits')),
    ),
    for (final name in names.keys)
      linkRow(name, names[name]!, K.api, () => guard(() => configure(name))),
  ]);
  Widget login() => Center(
    child: SingleChildScrollView(
      child: SizedBox(
        width: 345,
        child: vertical([
          Center(child: brand()),
          const SizedBox(height: 20),
          Center(
            child: txt('Unlock your vault', size: 18, weight: FontWeight.w700),
          ),
          TextField(
            controller: pass,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Vault password'),
            onSubmitted: (_) => unlock(),
          ),
          if (loginError.isNotEmpty)
            txt(loginError, color: Colors.red.shade800),
          action('Unlock', K.lock_open_outlined, unlock, primary: true),
        ]),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final screen = locked ? login() : shell();
    return Scaffold(
      body: MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(
            MediaQuery.textScalerOf(context).scale(14) / 14 * zoom,
          ),
        ),
        child: CallbackShortcuts(
          bindings: {
            if (!locked)
              const SingleActivator(LogicalKeyboardKey.f1): () =>
                  guard(openGuide),
            for (final k in [
              LogicalKeyboardKey.equal,
              LogicalKeyboardKey.numpadAdd,
              LogicalKeyboardKey.minus,
              LogicalKeyboardKey.numpadSubtract,
              LogicalKeyboardKey.digit0,
            ])
              SingleActivator(
                k,
                meta: Platform.isMacOS,
                control: !Platform.isMacOS,
              ): () => resizeText(
                k == LogicalKeyboardKey.digit0
                    ? 0
                    : (k == LogicalKeyboardKey.minus ||
                          k == LogicalKeyboardKey.numpadSubtract)
                    ? -1
                    : 1,
              ),
            SingleActivator(
              LogicalKeyboardKey.equal,
              shift: true,
              meta: Platform.isMacOS,
              control: !Platform.isMacOS,
            ): () =>
                resizeText(1),

            if (!locked)
              SingleActivator(
                LogicalKeyboardKey.keyN,
                meta: Platform.isMacOS,
                control: !Platform.isMacOS,
              ): () =>
                  nav('Workspace'),
            if (!locked && page == 'Project' && draft != null)
              SingleActivator(
                LogicalKeyboardKey.keyS,
                meta: Platform.isMacOS,
                control: !Platform.isMacOS,
              ): () =>
                  guard(saveTab),
            if (!locked)
              SingleActivator(
                LogicalKeyboardKey.keyO,
                meta: Platform.isMacOS,
                control: !Platform.isMacOS,
              ): () =>
                  guard(pickProject),
          },
          child: FocusScope(
            autofocus: true,
            child: Listener(
              onPointerDown: (_) => lastActivity = DateTime.now(),
              onPointerSignal: (_) => lastActivity = DateTime.now(),
              child: Stack(
                children: [
                  Positioned.fill(child: screen),
                  if (busy != null) ...[
                    const ModalBarrier(
                      dismissible: false,
                      color: Color(0x661e1f22),
                    ),
                    Center(
                      child: box(
                        horizontal([
                          const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          label(busy!),
                        ]),
                        pad: 20,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
