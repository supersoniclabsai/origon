import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:isolate';
import 'package:path/path.dart' as p;
import 'package:crypto/crypto.dart';
import 'engine.dart';
import 'practice.dart';
import 'trace.dart';

String digest(String s) => sha256.convert(utf8.encode(s)).toString();
String scope(String dir) =>
    dir.isEmpty ? '' : digest(Platform.isWindows ? dir.toLowerCase() : dir);
Obj contextOf(Obj row) {
  try {
    final d = jsonDecode(row['requestID']);
    if (d is Obj) return d;
  } catch (_) {}
  return {};
}

String slice(String input, int max) {
  if (input.length <= max) return input;
  if (max < 2) return '';
  var cut = max - 1;
  if (input.codeUnitAt(cut - 1) >> 10 == 54) cut--;
  return '${input.substring(0, cut)}…';
}

String lineOf(String s, int width) =>
    slice(s.replaceAll(RegExp(r'\s+'), ' ').trim(), width);
const ignored = {
  'node_modules',
  'target',
  'dist',
  'build',
  'out',
  'vendor',
  'coverage',
  '__pycache__',
  'venv',
  'pods',
  'deriveddata',
  'cache',
  'third_party',
  'generated',
  'packages-lock',
};
const supported = {
  'md',
  'mdx',
  'markdown',
  'txt',
  'rst',
  'dart',
  'ts',
  'tsx',
  'js',
  'jsx',
  'mjs',
  'cjs',
  'py',
  'swift',
  'c',
  'h',
  'cc',
  'cpp',
  'hpp',
  'go',
  'rs',
  'html',
  'css',
  'scss',
  'json',
  'xml',
  'toml',
  'yaml',
  'yml',
  'sql',
  'sh',
  'java',
  'kt',
  'rb',
  'cs',
  'php',
  'scala',
  'lean',
  'lua',
  'vue',
  'svelte',
  'zig',
  'gradle',
  'cmake',
  'csv',
  'tex',
  'r',
  'ex',
  'exs',
  'graphql',
  'typ',
  'org',
  'logtxt',
  'tf',
};
bool eligible(String name) {
  final low = name.toLowerCase();
  return !low.startsWith('.') &&
      !RegExp(
        r'(secret|credential|password|private[-_]?key|^id_rsa|\.min\.|package-lock|^token[s]?\.)',
      ).hasMatch(low) &&
      (supported.contains(low.split('.').last) ||
          ['readme', 'makefile', 'dockerfile', 'license'].contains(low));
}

bool allowed(String root, String rel) {
  if (rel.isEmpty ||
      p.isAbsolute(rel) ||
      rel.contains('\\') ||
      rel.contains(':') ||
      rel.contains('\x00'))
    return false;
  final parts = rel.split('/');
  if (parts.any(
    (s) =>
        s.isEmpty ||
        s.startsWith('.') ||
        s.trim() != s ||
        ignored.contains(s.toLowerCase()),
  ))
    return false;
  return eligible(parts.last) &&
      p.isWithin(root, p.normalize(p.join(root, rel)));
}

File safeFile(String root, String rel, {bool create = false}) {
  demand(
    allowed(root, rel),
    'Choose a supported project file. Hidden paths and common secret files are excluded.',
  );
  demand(
    Directory(root).resolveSymbolicLinksSync() == root,
    'The project path has changed.',
  );
  var dir = root;
  for (final part in rel.split('/')..removeLast()) {
    dir = p.join(dir, part);
    final kind = FileSystemEntity.typeSync(dir, followLinks: false);
    if (create && kind == FileSystemEntityType.notFound) {
      Directory(dir).createSync();
    } else {
      demand(kind == FileSystemEntityType.directory, 'Unsafe folder path.');
    }
  }
  final file = File(p.join(dir, rel.split('/').last));
  demand(
    FileSystemEntity.typeSync(file.path, followLinks: false) ==
        (create ? FileSystemEntityType.notFound : FileSystemEntityType.file),
    create
        ? 'That file already exists.'
        : 'The source moved or is a symbolic link.',
  );
  return file;
}

class Doc {
  final String path, text, version, hash;
  final bool bom;
  late final String name = path.split('/').last,
      ext = name.split('.').last.toLowerCase();
  late final bool markdown = ['md', 'mdx', 'markdown'].contains(ext);
  late final List<String> pendingTasks = markdown
      ? RegExp(
          r'^[ \t]*[-*] \[ \][ \t]+(.+)',
          multiLine: true,
        ).allMatches(text).take(12).map((m) => lineOf(m[1]!, 240)).toList()
      : const [];
  late final String title = markdown
      ? (meta('title') ??
            RegExp(
              r'^#\s+(.+)$',
              multiLine: true,
            ).firstMatch(text)?[1]?.trim() ??
            name)
      : name;
  late final String summary =
      meta('summary') ??
      lineOf(
        text
            .split('\n')
            .firstWhere(
              (line) =>
                  line.trim().length > 18 &&
                  !line.startsWith('#') &&
                  !line.startsWith('---'),
              orElse: () => path,
            ),
        150,
      );
  String? meta(String field) {
    if (!markdown || !text.startsWith('---')) return null;
    final header = text.split('\n---').first;
    return RegExp('^$field: *(.+)', multiLine: true)
        .firstMatch(header)?[1]
        ?.trim()
        .replaceAll(RegExp('^["\\x27]|["\\x27]\$'), '');
  }

  Doc(this.path, this.text, this.version, this.hash, this.bom);
  String get section => path.contains('/') ? path.split('/').first : 'Root';
  Iterable<String> get links sync* {
    if (markdown) {
      for (final m in RegExp(
        r'\[\[([^\]|#\n]+)[^\]\n]*\]\]|\]\(<?([^)>#\n]+)',
      ).allMatches(text)) {
        final to = (m[1] ?? m[2]!).trim();
        if (!to.contains('://') && !to.startsWith('mailto:')) yield to;
      }
    } else {
      for (final m in RegExp(
        '(?:from|import|require|#include|export)\\s*\\(?["\\x27]([^"\\x27]+)',
      ).allMatches(text)) {
        final rel = m[1]!;
        if (rel.startsWith('.') || rel.contains('/') || rel.contains('.'))
          yield rel;
      }
    }
  }
}

String statKey(FileStat stat) =>
    '${stat.modified.microsecondsSinceEpoch}:${stat.size}:${stat.changed.microsecondsSinceEpoch}';
Doc readDoc(File file, String rel) {
  final stat = file.statSync();
  demand(stat.size <= 1024 * 1024, 'Open a file under 1 MiB.');
  final bytes = file.readAsBytesSync();
  demand(!bytes.contains(0), 'This is a binary file.');
  final text = utf8.decode(bytes);
  return Doc(
    rel,
    text,
    statKey(stat),
    sha256.convert(bytes).toString(),
    bytes.length >= 3 && bytes[0] == 239 && bytes[1] == 187 && bytes[2] == 191,
  );
}

Doc writeDoc(String root, String rel, String value, {Doc? before}) {
  final file = safeFile(root, rel, create: before == null);
  final bytes = [
    if (before?.bom == true) ...[239, 187, 191],
    ...utf8.encode(value),
  ];
  demand(bytes.length <= 1024 * 1024, 'Save a file under 1 MiB.');
  final tmp = File('${file.path}.${uuid()}.tmp');
  try {
    tmp.createSync(exclusive: true);
    if (!Platform.isWindows) {
      final mode = before == null
          ? '600'
          : (file.statSync().mode & 511).toRadixString(8);
      demand(
        Process.runSync('/bin/chmod', [mode, tmp.path]).exitCode == 0,
        'Cannot preserve file permissions.',
      );
    }
    tmp.writeAsBytesSync(bytes, flush: true);
    if (before != null) {
      demand(
        readDoc(safeFile(root, rel), rel).hash == before.hash,
        'File changed on disk. Copy your draft before reloading.',
      );
      tmp.renameSync(file.path);
    } else {
      file.createSync(exclusive: true);
      tmp.renameSync(file.path);
    }
    return readDoc(file, rel);
  } finally {
    if (tmp.existsSync()) tmp.deleteSync();
  }
}

typedef Delta = ({
  Map<String, Doc> updated,
  Set<String> paths,
  int skipped,
  bool limited,
});
Future<Delta> indexProject(String root, Map<String, String> cache) =>
    Isolate.run(() => walk(root, cache));
Delta walk(String root, Map<String, String> cache) {
  final updated = <String, Doc>{}, paths = <String>{};
  int skipped = 0, total = 0, seen = 0;
  bool limited = false;
  void visit(Directory d, String prefix, int depth) {
    if (depth > 20 || limited) return;
    try {
      final list = d.listSync(followLinks: false)
        ..sort((a, b) => a.path.compareTo(b.path));
      for (final entry in list) {
        if (++seen > 60000 || paths.length >= 6000 || limited) {
          limited = true;
          return;
        }
        final name = p.basename(entry.path);
        if (name.startsWith('.') || ignored.contains(name.toLowerCase()))
          continue;
        final rel = '$prefix$name';
        if (entry is Directory) {
          visit(entry, '$rel/', depth + 1);
          continue;
        }
        if (entry is! File || !allowed(root, rel)) continue;
        try {
          final stat = entry.statSync();
          if (stat.size > 1024 * 1024) {
            skipped++;
            continue;
          }
          if (total + stat.size > 48 * 1024 * 1024) {
            limited = true;
            return;
          }
          total += stat.size;
          if (cache[rel] != statKey(stat))
            updated[rel] = readDoc(safeFile(root, rel), rel);
          paths.add(rel);
        } catch (_) {
          skipped++;
        }
      }
    } on FileSystemException {
      skipped++;
    }
  }

  visit(Directory(root), '', 0);
  return (updated: updated, paths: paths, skipped: skipped, limited: limited);
}

class Index {
  final docs = <String, Doc>{};
  final edges = <String, Set<String>>{},
      back = <String, Set<String>>{},
      missing = <String, Set<String>>{};
  final aliases = <String, String?>{};
  bool limited = false;
  int skipped = 0;
  void update(Delta changes) {
    limited = changes.limited;
    skipped = changes.skipped;
    if (changes.updated.isEmpty &&
        docs.length == changes.paths.length &&
        changes.paths.containsAll(docs.keys))
      return;
    docs.removeWhere((k, _) => !changes.paths.contains(k));
    docs.addAll(changes.updated);
    link();
  }

  void link() {
    aliases.clear();
    edges.clear();
    back.clear();
    missing.clear();
    for (final d in docs.values) {
      for (final key in {
        d.name,
        d.title,
        p.posix.basenameWithoutExtension(d.path),
      }) {
        final k = key.toLowerCase();
        aliases[k] = aliases.containsKey(k) && aliases[k] != d.path
            ? null
            : d.path;
      }
    }
    for (final d in docs.values) {
      for (var ref in d.links.take(500)) {
        try {
          ref = Uri.decodeComponent(ref);
        } catch (_) {}
        String? found;
        for (final prefix in [p.posix.dirname(d.path), '.']) {
          final target = p.posix.normalize(p.posix.join(prefix, ref));
          for (final ext in [
            '',
            '.md',
            '/index.md',
            '.ts',
            '.tsx',
            '.js',
            '.py',
            '.dart',
          ]) {
            if (docs.containsKey(target + ext)) {
              found = target + ext;
              break;
            }
          }
          if (found != null) break;
        }
        found ??= aliases[ref.toLowerCase()];
        if (found == null) {
          if (d.markdown) (missing[d.path] ??= {}).add(ref);
          continue;
        }
        if (found == d.path) continue;
        (edges[d.path] ??= {}).add(found);
        (back[found] ??= {}).add(d.path);
      }
    }
  }

  List<Doc> find(String query) {
    final q = query.trim().toLowerCase();
    final words = q.split(RegExp(r'\s+')).toSet().take(10);
    final scores = <Doc, int>{};
    for (final d in docs.values) {
      if (q.isEmpty) {
        scores[d] = d.markdown ? 1 : 0;
        continue;
      }
      final title = '${d.title} ${d.path}'.toLowerCase(),
          body = d.text.toLowerCase();
      int score = 0;
      for (final term in words) {
        if (title.contains(term)) score += 8;
        if (body.contains(term)) score++;
      }
      if (score > 0) scores[d] = score + (body.contains(q) ? 4 : 0);
    }
    return scores.keys.toList()..sort(
      (a, b) => scores[b]!.compareTo(scores[a]!) != 0
          ? scores[b]!.compareTo(scores[a]!)
          : a.path.compareTo(b.path),
    );
  }

  String markdown(String name) {
    final out = StringBuffer(
      '# $name\n\nProject index · ${docs.length} files\n',
    );
    final groups = <String, List<Doc>>{};
    for (final d in find('')) {
      (groups[d.section] ??= []).add(d);
    }
    for (final e in groups.entries) {
      out.writeln('\n## ${e.key}\n');
      for (final d in e.value) {
        out.writeln(
          '- [${d.title}](<${Uri.encodeFull(d.path)}>)${d.markdown ? ' — ${d.summary}' : ''}',
        );
        for (final to in edges[d.path] ?? <String>{}) {
          out.writeln('  - → [${docs[to]!.title}](<${Uri.encodeFull(to)}>)');
        }
      }
    }
    return out.toString();
  }
}

class MemoryNode {
  final int start, end;
  final String summary;
  final MemoryNode? left, right;
  const MemoryNode(this.start, this.end, this.summary, [this.left, this.right]);
  static List<MemoryNode> view(List<String> texts, {int tail = 6}) {
    final roots = <MemoryNode>[];
    for (final (i, text) in texts.indexed) {
      var n = MemoryNode(i, i, lineOf(text, 360));
      if (i < texts.length - tail) {
        while (roots.isNotEmpty &&
            roots.last.end - roots.last.start == n.end - n.start) {
          final a = roots.removeLast();
          n = MemoryNode(
            a.start,
            n.end,
            '${slice(a.summary, 155)} · ${slice(n.summary, 195)}',
            a,
            n,
          );
        }
      }
      roots.add(n);
    }
    return roots;
  }
}

String stripContext(String text) {
  final body = text.endsWith('[/Origon workspace instructions]')
      ? text.split(ruleHeader).first
      : text;
  return body.split('\n\n[Origon project context · ').first;
}

String messageBody(Obj row) {
  final text = row['text'] as String;
  if (row['type'] == 'answer' && (contextOf(row)['gitReport'] == true)) {
    return ChangeReport.parse(text)?.answer ?? text;
  }
  if (row['type'] == 'answer') return text;
  final visible = stripContext(text);
  return contextOf(row)['watermark'] == null ? visible : unmark(visible);
}

Set<String> keywords(String text) =>
    RegExp(r'[\p{L}\p{N}_-]{3,}', unicode: true)
        .allMatches(text.toLowerCase())
        .map((m) => m[0]!)
        .where(
          (s) => !const {
            'and',
            'the',
            'this',
            'that',
            'what',
            'are',
            'with',
            'for',
            'how',
            'should',
            'our',
            'from',
            'about',
            'use',
            'can',
            'was',
            'que',
            'com',
            'uma',
            'como',
            'para',
            'por',
          }.contains(s),
        )
        .take(180)
        .toSet();
List<Signed> matchingNotes(List<Signed> notes, String query) {
  final terms = keywords(query);
  final scored = [
    for (final (i, r) in notes.indexed)
      (
        r,
        keywords(r.title).intersection(terms).length * 3 +
            keywords(r.first['text']).intersection(terms).length,
        i,
      ),
  ];
  scored.sort(
    (a, b) => b.$2 != a.$2 ? b.$2.compareTo(a.$2) : a.$3.compareTo(b.$3),
  );
  return scored
      .where((e) => e.$2 > 0 || e.$3 < 2)
      .take(5)
      .map((e) => e.$1)
      .toList();
}

String compactHistory(List<Obj> rows, {int budget = 12000, String query = ''}) {
  final input = [
    for (final row in rows) '${row['type']} · ${messageBody(row)}',
  ];
  final all = input.join('\n\n');
  if (all.length <= budget) return all;
  final recent = <String>[];
  int left = budget * 3 ~/ 4;
  for (final s in input.reversed) {
    if (s.length + 2 > left && recent.length >= 2) break;
    final piece = slice(s, math.min(left, math.max(budget ~/ 4, 200)));
    if (piece.isEmpty) break;
    recent.insert(0, piece);
    left -= piece.length + 2;
  }
  final roots = MemoryNode.view(
    input.sublist(0, input.length - recent.length),
    tail: 0,
  );
  final keys = keywords(query);
  final ranked = <({int line, int score, String passage})>[];
  if (keys.isNotEmpty) {
    for (var i = 0; i < input.length - recent.length; i++) {
      final lower = input[i].toLowerCase();
      final hits = keys.map(lower.indexOf).where((v) => v >= 0).toList()
        ..sort();
      if (hits.isEmpty) continue;
      final begin = math.max(0, hits.first - 65);
      ranked.add((
        line: i + 1,
        score: hits.length,
        passage: lineOf(input[i].substring(begin), math.min(340, budget ~/ 9)),
      ));
    }
    ranked.sort(
      (a, b) => b.score == a.score
          ? b.line.compareTo(a.line)
          : b.score.compareTo(a.score),
    );
  }
  final recall = ranked
      .take(2)
      .map((item) => '#${item.line} ${item.passage}\n')
      .join();
  final notes =
      recall +
      roots.map((n) => '#${n.start + 1}–${n.end + 1} ${n.summary}').join('\n');
  final suffix = recent.join('\n\n');
  return slice(
        'Older excerpts\n$notes',
        math.max(0, budget - suffix.length - 2),
      ) +
      '\n\n' +
      suffix;
}
