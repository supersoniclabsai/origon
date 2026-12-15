part of 'versioning.dart';

const _viewFlags = [
  '--relative',
  '--no-renames',
  '--no-ext-diff',
  '--no-textconv',
  '--no-color',
];

String? commitId(String id) {
  if (!id.startsWith('Committed ')) return null;
  final token = id.split(' ')[1];
  return _hash.hasMatch(token) ? token : null;
}

class FileChange {
  final String path, status;
  final int added, removed;
  final bool binary;
  FileChange(this.path, this.status, this.added, this.removed, this.binary);
  String get kind => switch (status.trim()) {
    'A' || '??' => 'Added',
    'D' => 'Deleted',
    'UU' || 'AA' || 'DD' || 'AU' || 'UA' || 'DU' || 'UD' => 'Conflict',
    _ => 'Edited',
  };
}

typedef GitVersion = ({String id, String title, String date});
GitVersion _version(String data) {
  final parts = data.split('\x00');
  demand(
    parts.length == 3 && _hash.hasMatch(parts.first),
    'This version is unavailable.',
  );
  return (id: parts.first, title: parts[2].trim(), date: parts[1]);
}

Future<List<GitVersion>> gitVersions(String root) async {
  final git = _cli(root);
  if ((await git.head()).isEmpty) return [];
  final log = await git.read([
    'log',
    '--no-show-signature',
    '-n',
    '20',
    '--format=%H%x00%cI%x00%s',
    '--',
    '.',
  ]);
  return const LineSplitter()
      .convert(log)
      .where((l) => l.isNotEmpty)
      .map(_version)
      .toList();
}

class ChangeSet {
  final GitVersion? version;
  final List<FileChange> files;
  final String root, base;
  const ChangeSet(this.root, this.base, this.version, this.files);
  int get added => files.fold(0, (v, f) => v + f.added);
  int get removed => files.fold(0, (v, f) => v + f.removed);

  static Future<ChangeSet> read(String root, String? id) async {
    final git = _cli(root);
    final names = <String, String>{};
    GitVersion? version;
    var base = '';
    if (id != null) {
      demand(_hash.hasMatch(id), 'Invalid commit reference.');
      version = _version(
        await git.read([
          'show',
          '--no-show-signature',
          '-s',
          '--format=%H%x00%cI%x00%s',
          id,
        ], failure: 'This version is unavailable in this folder.'),
      );
      final status = (await git.read([
        'show',
        '--format=',
        '--no-show-signature',
        ..._viewFlags,
        '--name-status',
        '-z',
        id,
        '--',
        '.',
      ])).split('\x00');
      for (int i = 0; i + 1 < status.length; i += 2) {
        names[status[i + 1]] = status[i];
      }
    } else {
      final prefix = (await git.read([
        'rev-parse',
        '--show-prefix',
      ], failure: 'Open a Git project to view changes.')).trimRight();
      base = await git.head();
      names.addAll(await git.status(prefix, null));
    }
    final data = await git.read([
      if (id != null) ...[
        'show',
        '--format=',
        '--no-show-signature',
      ] else
        'diff',
      ..._viewFlags,
      '--numstat',
      '-z',
      if (id != null) id else if (base.isNotEmpty) base else '--cached',
      '--',
      '.',
    ]);
    final stats = <String, (int, int, bool)>{};
    for (final row in data.split('\x00')) {
      final tokens = row.split('\t');
      if (tokens.length < 3) continue;
      stats[tokens.skip(2).join('\t')] = (
        int.tryParse(tokens[0]) ?? 0,
        int.tryParse(tokens[1]) ?? 0,
        tokens.first == '-',
      );
    }
    final files = <FileChange>[];
    for (final e in names.entries) {
      final (a, d, b) = stats[e.key] ?? (0, 0, false);
      files.add(FileChange(e.key, e.value, a, d, b));
    }
    int priority(FileChange file) => switch (file.kind) {
      'Conflict' => 0,
      'Edited' => 1,
      'Added' => 2,
      _ => 3,
    };
    files.sort(
      (a, b) => priority(a) == priority(b)
          ? a.path.compareTo(b.path)
          : priority(a) - priority(b),
    );
    return ChangeSet(root, base, version, files);
  }

  Future<List<EditLine>> lines(FileChange file) async {
    if (file.binary) throw const Notice('Binary file. No text preview.');
    if (file.status == '??') {
      demand(allowed(root, file.path), 'This file type has no preview.');
      final text = readDoc(safeFile(root, file.path), file.path).text;
      return [
        for (final (i, s) in const LineSplitter().convert(text).indexed)
          EditLine(null, i + 1, s),
      ];
    }
    final id = version?.id;
    final result = await _cli(root).read([
      if (id != null) ...[
        'show',
        '--format=',
        '--no-show-signature',
      ] else
        'diff',
      ..._viewFlags,
      '--unified=3',
      '--no-indent-heuristic',
      if (id != null) id else if (base.isNotEmpty) base else '--cached',
      '--',
      file.path,
    ]);
    return parsePatch(result);
  }
}

Future<Obj> gitSummary(String root, String id) async {
  final sha = commitId(id);
  if (sha == null) return {};
  try {
    final set = await ChangeSet.read(root, sha);
    return {
      'count': set.files.length,
      'added': set.added,
      'removed': set.removed,
    };
  } catch (_) {
    return {};
  }
}

class EditLine {
  final int? oldLine, newLine;
  final String text;
  EditLine(this.oldLine, this.newLine, this.text);
  bool get gap => oldLine == null && newLine == null;
  bool get added => oldLine == null && newLine != null;
  bool get removed => oldLine != null && newLine == null;
}

List<EditLine> parsePatch(String patch) {
  final header = RegExp(r'^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@');
  final result = <EditLine>[];
  int? before, after;
  for (final line in const LineSplitter().convert(patch)) {
    final match = header.firstMatch(line);
    if (match != null) {
      before = int.parse(match[1]!);
      after = int.parse(match[2]!);
      if (result.isNotEmpty) result.add(EditLine(null, null, ''));
      continue;
    }
    if (before == null || after == null || line.isEmpty) continue;
    switch (line[0]) {
      case '+':
        result.add(EditLine(null, after++, line.substring(1)));
      case '-':
        result.add(EditLine(before++, null, line.substring(1)));
      case ' ':
        result.add(EditLine(before++, after++, line.substring(1)));
    }
  }
  return result;
}

List<(EditLine?, EditLine?)> splitChanges(List<EditLine> lines) {
  final out = <(EditLine?, EditLine?)>[];
  int i = 0;
  while (i < lines.length) {
    final row = lines[i];
    if (!row.added && !row.removed) {
      out.add((row, row));
      i++;
      continue;
    }
    final old = <EditLine>[], fresh = <EditLine>[];
    while (i < lines.length && lines[i].removed) {
      old.add(lines[i++]);
    }
    while (i < lines.length && lines[i].added) {
      fresh.add(lines[i++]);
    }
    for (int j = 0; j < old.length || j < fresh.length; j++) {
      out.add((
        j < old.length ? old[j] : null,
        j < fresh.length ? fresh[j] : null,
      ));
    }
  }
  return out;
}
