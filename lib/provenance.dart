import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'brain.dart';
import 'engine.dart';
import 'versioning.dart';
import 'visual_match.dart';
import 'trace.dart';

const projectLicense = 'Origon project v1';
const projectFormat = 'origon-project-proof/1';
const triggers = {
  'manual': 'Signed version',
  'editor': 'Editor save',
  'agent': 'Agent edit session',
};
const _assets = {
  'pdf',
  'docx',
  'xlsx',
  'pptx',
  'odt',
  'rtf',
  'ipynb',
  'epub',
  'svg',
  'png',
  'jpg',
  'jpeg',
  'gif',
  'webp',
  'avif',
  'heic',
  'tiff',
  'tif',
  'psd',
  'ai',
  'wav',
  'mp3',
  'flac',
  'm4a',
  'ogg',
  'mov',
  'mp4',
  'webm',
  'blend',
  'glb',
  'gltf',
  'obj',
  'stl',
};
const _maxFiles = 4096;
const _maxSize = 512 * 1024 * 1024;
final _digest = RegExp(r'^[a-f0-9]{64}$');
final _nonce = RegExp(r'^[a-f0-9]{32}$');
final _secret = RegExp(
  r'(secret|credential|password|private[-_]?key|^id_rsa|^tokens?\.)',
  caseSensitive: false,
);
bool isVersion(Signed r) => r.first['license'] == projectLicense;
bool _component(String s) =>
    s.isNotEmpty &&
    s == s.trim() &&
    !s.startsWith('.') &&
    !RegExp(r'[\\:\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]').hasMatch(s) &&
    !ignored.contains(s.toLowerCase()) &&
    !_secret.hasMatch(s);
bool covered(String name) {
  final parts = name.split('/');
  final file = parts.last.toLowerCase();
  return name.length <= 2048 &&
      parts.every(_component) &&
      !file.endsWith('.origon.json') &&
      (eligible(file) || _assets.contains(file.split('.').last));
}

typedef _Stats = Map<String, String>;
_Stats _paths(String root, {required bool sourceOnly}) {
  demand(
    Directory(root).resolveSymbolicLinksSync() == root,
    'The project folder moved. Reopen it to sign.',
  );
  final results = <String, String>{};
  int total = 0;
  void visit(String dir, String prefix) {
    for (final entry in Directory(dir).listSync(followLinks: false)) {
      final name = p.basename(entry.path);
      if (!_component(name)) continue;
      final rel = '$prefix$name';
      if (entry is Directory) {
        visit(entry.path, '$rel/');
      } else if (entry is File &&
          covered(rel) &&
          (!sourceOnly || eligible(name))) {
        final stat = entry.statSync();
        demand(
          stat.type == FileSystemEntityType.file,
          'A project file moved. Try again.',
        );
        results[rel] = statKey(stat);
        total += stat.size;
        demand(
          results.length <= _maxFiles && total <= _maxSize,
          'Open a smaller project folder. A version can include up to 4,096 files and 512 MiB.',
        );
      }
    }
  }

  visit(root, '');
  return results;
}

Future<List<Obj>> scanProject(String root, {bool sourceOnly = false}) =>
    Isolate.run(() async {
      final before = _paths(root, sourceOnly: sourceOnly);
      final files = <Obj>[];
      for (final name in before.keys.toList()..sort()) {
        final full = p.joinAll([root, ...name.split('/')]);
        demand(
          File(full).resolveSymbolicLinksSync() == full &&
              FileSystemEntity.typeSync(full, followLinks: false) ==
                  FileSystemEntityType.file,
          'A file moved or became a link. Try again.',
        );
        final item = await fingerprintFile(full);
        files.add({...item, 'name': name});
      }
      final after = _paths(root, sourceOnly: sourceOnly);
      demand(
        before.length == after.length &&
            before.keys.every((n) => before[n] == after[n]),
        'The project changed during signing. Try again.',
      );
      return files;
    });

Future<Obj> _newCodeIndex(String root, List<Obj> changed) => Isolate.run(() {
  final index = <String, dynamic>{};
  var budget = 12000, remaining = 1024 * 1024;
  final code = RegExp(
    r'\.(dart|js|jsx|mjs|ts|tsx|py|rb|go|kt|java|rs|c|h|cpp|hpp|cs|swift|scala|php|lua|sql|sh|vue|svelte)$',
    caseSensitive: false,
  );
  for (final file in changed) {
    final name = file['name'] as String;
    if (budget < 3 || remaining <= 0) break;
    if (!code.hasMatch(name) ||
        file['bytes'] > 196608 ||
        file['bytes'] > remaining ||
        index.containsKey(file['digest']))
      continue;
    try {
      final data = safeFile(root, name).readAsBytesSync();
      remaining -= data.length;
      if (sha256.convert(data).toString() != file['digest']) continue;
      final shapes = codeShapes(utf8.decode(data));
      if (shapes.length < 3) continue;
      final compact = Map.fromEntries(shapes.entries.take(budget));
      index[file['digest']] = compact;
      budget -= compact.length;
    } on FormatException {
      continue;
    } on FileSystemException {
      continue;
    } on Notice {
      continue;
    }
  }
  return index;
});

List<int> _bytes(String h) {
  demand(_digest.hasMatch(h));
  return [
    for (int i = 0; i < 64; i += 2) int.parse(h.substring(i, i + 2), radix: 16),
  ];
}

List<int> _leaf(Obj f) {
  demand(
    (f.length == 4 || f.length == 5 && _nonce.hasMatch(f['visual'])) &&
        covered(f['name']) &&
        f['bytes'] is int &&
        f['bytes'] >= 0 &&
        f['bytes'] <= _maxSize &&
        _digest.hasMatch(f['digest']) &&
        _nonce.hasMatch(f['salt']),
  );
  return sha256.convert([
    0,
    ...utf8.encode(
      'origon/file/1\n${f['salt']}\n${f['bytes']}\n${f['digest']}\n${f['visual'] ?? '-'}\n${f['name']}',
    ),
  ]).bytes;
}

List<int> _pair(List<int> a, List<int> b) =>
    sha256.convert([1, ...a, ...b]).bytes;
int _split(int n) => 1 << ((n - 1).bitLength - 1);

// Use the same split for the root, the disclosure path and the verifier.
String fileRoot(List<Obj> files, {int? disclose, List<String>? siblings}) {
  demand(files.isNotEmpty && files.length <= _maxFiles);
  for (var i = 1; i < files.length; i++) {
    demand((files[i - 1]['name'] as String).compareTo(files[i]['name']) < 0);
  }
  List<int> tree(int start, int n) {
    if (n == 1) return _leaf(files[start]);
    final k = _split(n);
    final a = tree(start, k), b = tree(start + k, n - k);
    if (disclose != null && disclose >= start && disclose < start + n) {
      siblings!.add(hex(disclose < start + k ? b : a));
    }
    return _pair(a, b);
  }

  return hex(tree(0, files.length));
}

String _fromPath(Obj file, int index, int size, List siblings) {
  demand(index >= 0 && index < size && siblings.length <= 12);
  int used = 0;
  List<int> tree(int i, int n) {
    if (n == 1) return _leaf(file);
    final k = _split(n);
    if (i < k) return _pair(tree(i, k), _bytes(siblings[used++]));
    final right = tree(i - k, n - k);
    return _pair(_bytes(siblings[used++]), right);
  }

  final root = tree(index, size);
  demand(used == siblings.length);
  return hex(root);
}

String _statement(Obj? note) {
  if (note == null) return '';
  demand(
    note.length == 2 &&
        _nonce.hasMatch(note['salt']) &&
        note['text'] is String &&
        note['text'].trim().isNotEmpty &&
        note['text'].length <= 3000,
  );
  return digest('origon/decision/1\n${note['salt']}\n${note['text']}');
}

class ProjectVersion {
  final Signed record;
  final Obj info;
  ProjectVersion(this.record) : info = contextOf(record.first) {
    demand(
      isVersion(record) &&
          record.rows.length == 1 &&
          record.first['type'] == 'note' &&
          record.first['files'].isEmpty &&
          info.length == 10 &&
          info['format'] == 'origon-project/1' &&
          info['project'] is String &&
          info['project'].isNotEmpty &&
          _nonce.hasMatch(info['series']) &&
          info['number'] is int &&
          number >= 1 &&
          info['total'] is int &&
          count >= 1 &&
          count <= _maxFiles &&
          _digest.hasMatch(root) &&
          triggers.containsKey(info['trigger']) &&
          (info['previous'] == '' || _digest.hasMatch(info['previous'])) &&
          (info['decision'] == '' || _digest.hasMatch(info['decision'])) &&
          (info['commit'] == '' ||
              RegExp(
                r'^([a-f0-9]{40}|[a-f0-9]{64})$',
              ).hasMatch(info['commit'])) &&
          (info['trigger'] == 'manual'
              ? record.first['responseID'] == ''
              : _digest.hasMatch(record.first['responseID'])),
    );
  }
  String get root => info['root'];
  int get number => info['number'];
  int get count => info['total'];
  String get title => info['project'];
  String get trigger => triggers[info['trigger']]!;
  String get event => record.hash;
  String? get stamped => record.dates[event];
  Obj? get statement => record.privateIndex?['note'];
  List<Obj> get files => (record.privateIndex!['files'] as List).cast<Obj>();
  void validateIndex() {
    demand(
      record.privateIndex != null &&
          files.length == count &&
          fileRoot(files) == root &&
          _statement(statement) == info['decision'],
      'The private index does not match the signed version.',
    );
  }
}

List<ProjectVersion> versionsFor(Vault vault, String dir) {
  if (dir.isEmpty) return [];
  final key = scope(dir);
  return [
    for (final r in vault.entries)
      if (isVersion(r) && r.privateIndex?['scope'] == key) ProjectVersion(r),
  ]..sort((a, b) => b.number.compareTo(a.number));
}

void _checkHistory(List<ProjectVersion> chain) {
  demand(chain.isNotEmpty);
  String prior = '';
  for (final (i, v) in chain.indexed) {
    demand(
      v.record.pub == chain.first.record.pub &&
          v.number == i + 1 &&
          v.info['previous'] == prior &&
          v.info['series'] == chain.first.info['series'] &&
          v.title == chain.first.title,
      'The project history is incomplete or out of order.',
    );
    prior = v.event;
  }
}

class ProjectLog {
  final Vault vault;
  ProjectLog(this.vault);
  Future<void> _last = Future.value();
  Future<ProjectVersion?> capture(
    String root, {
    String trigger = 'manual',
    String decision = '',
    Signed? source,
  }) {
    final generation = vault.generation;
    final job = _last.then((_) async {
      vault.check(generation);
      demand(
        vault.unlocked && root.isNotEmpty && triggers.containsKey(trigger),
      );
      final automatic = trigger != 'manual';
      demand(automatic == (source != null) && (!automatic || decision == ''));
      if (source != null) {
        demand(
          source.pub == vault.pub &&
              contextOf(source.first)['scope'] == scope(root) &&
              vault.entries.any(
                (e) =>
                    e.id == source.id &&
                    e.events.any((f) => f['hash'] == source.hash),
              ) &&
              (trigger == 'editor'
                  ? source.first['type'] == 'note'
                  : source.rows.last['type'] == 'answer'),
        );
      }
      final history = versionsFor(vault, root);
      final last = history.firstOrNull;
      if (last != null) {
        _checkHistory(history.reversed.toList());
        last.validateIndex();
      }
      final prior = {for (final f in last?.files ?? <Obj>[]) f['name']: f};
      final before = await gitHead(root);
      final items = await scanProject(root);
      final head = await gitHead(root);
      vault.check(generation);
      demand(
        before == head,
        'The Git revision changed. Sign the project again.',
      );
      demand(
        items.isNotEmpty,
        'No supported files found. Add a document, source file or media asset.',
      );
      if (trigger == 'editor') {
        demand(
          items.any(
            (item) =>
                item['name'] == source!.title &&
                item['digest'] == source.first['files'].single['digest'],
          ),
          'The saved file changed. Sign the current project again.',
        );
      }
      final files = <Obj>[
        for (final f in items)
          if (prior[f['name']]?['digest'] == f['digest'])
            prior[f['name']]!
          else
            {...f, 'salt': hex(rng(16))},
      ];
      var images = 0;
      for (final item in files) {
        if (!RegExp(
          r'\.(png|jpe?g|webp)$',
          caseSensitive: false,
        ).hasMatch(item['name']))
          continue;
        if (++images > 32) break;
        if (identical(item, prior[item['name']])) continue;
        final visual = await visualPrint(
          p.joinAll([root, ...(item['name'] as String).split('/')]),
          item,
        );
        vault.check(generation);
        if (visual != null) item['visual'] = visual;
      }
      final fingerprint = fileRoot(files);
      if (last?.root == fingerprint &&
          last?.info['commit'] == head &&
          decision.trim().isEmpty)
        return null;
      final note = decision.trim().isEmpty
          ? null
          : <String, dynamic>{'text': decision.trim(), 'salt': hex(rng(16))};
      final number = history.length + 1;
      final data = {
        'format': 'origon-project/1',
        'series': last?.info['series'] ?? hex(rng(16)),
        'project': p.basename(root),
        'number': number,
        'previous': last?.event ?? '',
        'total': files.length,
        'root': fingerprint,
        'commit': head,
        'trigger': trigger,
        'decision': _statement(note),
      };
      final shapes = await _newCodeIndex(root, [
        for (final file in files)
          if (!identical(file, prior[file['name']])) file,
      ]);
      vault.check(generation);
      final record = await vault.add(
        title: '${p.basename(root)} · Version $number',
        license: projectLicense,
        text: triggers[trigger]!,
        notice: 'A record of saved files. The signer name is self-declared.',
        request: jsonEncode(data),
        response: source?.hash ?? '',
        privateIndex: {
          'scope': scope(root),
          'files': files,
          if (shapes.isNotEmpty) 'shapes': shapes,
          if (note != null) 'note': note,
        },
      );
      return ProjectVersion(record);
    });
    _last = job.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return job;
  }
}

enum Disclosure {
  summary('Certificate only'),
  file('One file'),
  all('All file names');

  final String label;
  const Disclosure(this.label);
}

Obj exportProject(
  Vault vault,
  ProjectVersion version,
  Disclosure mode, {
  int index = 0,
  bool includeNote = false,
}) {
  final chain = [
    for (final r in vault.entries)
      if (isVersion(r) &&
          contextOf(r.first)['series'] == version.info['series'] &&
          contextOf(r.first)['number'] <= version.number)
        ProjectVersion(r),
  ]..sort((a, b) => a.number.compareTo(b.number));
  _checkHistory(chain);
  demand(chain.last.event == version.event && version.record.pub == vault.pub);
  version.validateIndex();
  final files = version.files;
  final siblings = <String>[];
  if (mode == Disclosure.file) {
    demand(index >= 0 && index < files.length);
    fileRoot(files, disclose: index, siblings: siblings);
  }
  if (includeNote) demand(version.statement != null);
  return vault.projectProof({
    'format': projectFormat,
    'mode': mode.name,
    'versions': chain.map((v) => v.record.raw).toList(),
    if (mode == Disclosure.all) 'files': files,
    if (mode == Disclosure.file) ...{
      'file': files[index],
      'index': index,
      'path': siblings,
    },
    if (includeNote) 'note': version.statement,
  });
}

class ProjectProof {
  final List<ProjectVersion> history;
  final Disclosure mode;
  final List<Obj> files;
  final String? note;
  ProjectVersion get version => history.last;
  ProjectProof._(this.history, this.mode, this.files, this.note);
  factory ProjectProof(Obj wrapper, String cert, {String? expectedKey}) {
    demand(wrapper.length == 2);
    final Obj data = jsonDecode(wrapper['payload']);
    demand(
      data['format'] == projectFormat &&
          data['versions'] is List &&
          data['versions'].isNotEmpty,
    );
    final String pub = data['versions'][0]['publicKey'];
    demand(
      expectedKey == null || expectedKey == pub,
      'This certificate uses a different signing key.',
    );
    verify(
      b64(pub),
      'Origon project proof v1\n${wrapper['payload']}',
      wrapper['signature'],
    );
    final chain = [
      for (final Obj raw in data['versions']) ProjectVersion(Signed(raw, cert)),
    ];
    _checkHistory(chain);
    final v = chain.last, mode = Disclosure.values.byName(data['mode']);
    final Obj? note = data['note'];
    if (note != null) demand(_statement(note) == v.info['decision']);
    final count = 3 + (note == null ? 0 : 1);
    final files = <Obj>[];
    switch (mode) {
      case Disclosure.summary:
        demand(data.length == count);
      case Disclosure.all:
        files.addAll((data['files'] as List).cast<Obj>());
        demand(
          data.length == count + 1 &&
              files.length == v.count &&
              fileRoot(files) == v.root,
        );
      case Disclosure.file:
        files.add(data['file']);
        demand(
          data.length == count + 3 &&
              _fromPath(files.single, data['index'], v.count, data['path']) ==
                  v.root,
        );
    }
    return ProjectProof._(chain, mode, files, note?['text']);
  }
}

class FileDelta {
  final List<String> added = [], modified = [], removed = [];
  final int total;
  int get changes => added.length + modified.length + removed.length;
  FileDelta(List<Obj> base, List<Obj> current) : total = current.length {
    final before = {for (final f in base) f['name']: f['digest']};
    for (final file in current) {
      final hash = before.remove(file['name']);
      if (hash == null) {
        added.add(file['name']);
      } else if (hash != file['digest']) {
        modified.add(file['name']);
      }
    }
    removed.addAll(before.keys.cast<String>());
  }
  String get summary => changes == 0
      ? 'No file changes'
      : [
          if (added.isNotEmpty) '${added.length} added',
          if (modified.isNotEmpty) '${modified.length} changed',
          if (removed.isNotEmpty) '${removed.length} removed',
        ].join(' · ');
}
