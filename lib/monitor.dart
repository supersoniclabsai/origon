import 'dart:async';
import 'dart:convert';
import 'package:unorm_dart/unorm_dart.dart' as norm;
import 'agents.dart';
import 'engine.dart';
import 'trace.dart';
import 'file_marks.dart';
import 'brain.dart';
import 'provenance.dart';

const stackSite = 'https://huggingface.co/spaces/HuggingFaceCode/in-the-stack';
const stackApi =
    'https://huggingfacecode-in-the-stack.hf.space/gradio_api/call/check_username';
Future<String> stackLookup(String user) async {
  demand(
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9-]{0,38}$').hasMatch(user),
    'Enter a GitHub username or organization.',
  );
  final (start, _) = await fetch(
    stackApi,
    headers: {'Content-Type': 'application/json'},
    data: utf8.encode(
      jsonEncode({
        'data': [user],
      }),
    ),
  );
  final id = jsonDecode(utf8.decode(start))['event_id'] as String;
  demand(
    RegExp(r'^[0-9a-f]{32}$').hasMatch(id),
    'The Stack lookup is unavailable.',
  );
  final (result, _) = await fetch('$stackApi/$id', timeout: 50);
  final stream = utf8.decode(result);
  final m = RegExp(r'event: complete\r?\ndata:\s*(\[.*\])').firstMatch(stream);
  demand(m != null, 'The Stack returned no result. Check the Space and retry.');
  final rows = (jsonDecode(m!.group(1)!) as List)
      .whereType<String>()
      .where((e) => e.isNotEmpty)
      .join('\n');
  demand(rows.isNotEmpty, 'The Stack lookup returned no data.');
  return 'GitHub · $user\n$stackSite\n\n' +
      rows.replaceAll('**', '') +
      '\n\nThis lookup covers the Stack v3 dataset. It cannot identify which models trained on a repository.';
}

String clean(String html) => html
    .replaceAll(RegExp('<[^>]*>'), ' ')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&amp;', '&')
    .replaceAll('&#39;', "'")
    .replaceAll('&quot;', '"')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
Future<String> pageText(String url) async =>
    utf8.decode((await fetch(url, timeout: 14)).$1, allowMalformed: true);
Future<List<Obj>> sources(bool oa) async {
  final page = await pageText(
    oa
        ? 'https://openai.com/news/rss.xml'
        : 'https://www.anthropic.com/research',
  );
  final pattern = oa
      ? RegExp(r'<link>(https://openai.com/index/[A-Za-z0-9-]+/?)</link>')
      : RegExp(r'href="(/research/[A-Za-z0-9-]+/?)"');
  final urls = pattern
      .allMatches(page)
      .map((m) => m[1]!)
      .map(
        (s) => oa
            ? s + (s.endsWith('/') ? '' : '/')
            : 'https://www.anthropic.com$s',
      )
      .toSet()
      .take(5);
  final out = <Obj>[];
  for (final url in urls) {
    try {
      final html = await pageText(url);
      final title = clean(
        RegExp(
              r'<title[^>]*>(.*?)</title>',
              dotAll: true,
            ).firstMatch(html)?[1] ??
            url,
      );
      final body = RegExp(r'<(p|pre)(?:\s[^>]*)?>(.*?)</\1>', dotAll: true)
          .allMatches(html)
          .take(400)
          .map((m) => clean(m[2]!))
          .where((s) => s.length > 35)
          .join('\n');
      if (body.length > 180)
        out.add({'title': title, 'text': body, 'url': url});
    } catch (_) {}
  }
  return out;
}

List<RegExpMatch> words(String s) =>
    RegExp(r'[\p{L}\p{N}]+', unicode: true).allMatches(s).toList();
List<String> foldWords(List<RegExpMatch> w) => w
    .map(
      (m) => norm
          .nfd(m[0]!.toLowerCase())
          .replaceAll(RegExp(r'\p{M}', unicode: true), ''),
    )
    .toList();
(String, List<Obj>) compareSample(List<Signed> records, List<Obj> articles) {
  final hits = <Obj>[];
  final result = compareText(records, articles, hits: hits);
  hits.sort((a, b) => (a['rank'] as int).compareTo(b['rank']));
  return (result, hits);
}

String compareText(
  List<Signed> records,
  List<Obj> articles, {
  List<Obj>? hits,
}) {
  final log = StringBuffer();
  final documents = [
    for (final r in records)
      if (!isReport(r) && !isVersion(r))
        for (final (i, row) in r.rows.indexed)
          (
            r,
            i,
            row['type'] == 'prompt' ? messageBody(row) : row['text'] as String,
          ),
  ];
  final projects = [
    for (final r in records)
      if (isVersion(r) && r.privateIndex != null)
        ProjectVersion(r)..validateIndex(),
  ];
  final shapes = <String, Shapes>{};
  var matches = 0;
  for (final article in articles) {
    final raw = article['text'] as String;
    final exact = digest(raw);
    final ids = locators(raw);
    if (article['fileMark'] is String) ids.add(article['fileMark']);
    final source = unmark(raw);
    final target = codeShapes(source);
    final sw = words(source), v = foldWords(sw);
    final index = <String, int>{};
    for (var j = 0; j <= v.length - 7; j++) {
      index[v.sublist(j, j + 7).join(' ')] = j;
    }
    final tags = RegExp(
      r'OG1-[a-fA-F0-9]{32}',
    ).allMatches(source).map((m) => m[0]!.toUpperCase()).toSet();
    log.writeln('\n${article['title']}');
    if (article['url'] != null) log.writeln(article['url']);
    log.writeln('Compared text SHA-256 · $exact');
    int found = 0;
    void report(
      Signed r,
      int i,
      List<String> lines, {
      required bool identical,
      String? similar,
    }) {
      if (lines.isEmpty) return;
      found++;
      matches++;
      final row = r.rows[i], hash = r.events[i]['hash'];
      log.writeln('\n${r.title} · ${row['type']} ${i + 1} · ${row['date']}');
      final ranked = identical
          ? 0
          : similar != null
          ? 1
          : lines.first.startsWith('Invisible') ||
                lines.first.startsWith('Fingerprint')
          ? 2
          : 3;
      hits?.add({
        'hash': hash,
        'title': r.title,
        'rank': ranked,
        'detail': (identical ? lines.first : similar ?? lines.first)
            .split('\n')
            .first,
      });
      log.writeln(lines.join('\n'));
      log.writeln('Signed event · $hash');
      if (row['type'] == 'answer')
        log.writeln('Linked prompt · ${row['previous']}');
      if (r.dates[hash] != null)
        log.writeln('Verified timestamp · ${r.dates[hash]}');
    }

    String similarity(Overlap hit, [String? original]) {
      final where = original == null
          ? ' in the file'
          : ' in the record (${codeLines(original, hit.source, hit.span)})';
      return 'Similar code · ${hit.count} shared patterns$where and in the sample (${codeLines(source, hit.sample, hit.span)}).';
    }

    for (final (r, i, text) in documents) {
      final row = r.rows[i], event = r.events[i];
      final hash = event['hash'] as String;
      final tag = contextOf(row)['watermark'];
      final block = (row['files'] as List)
          .whereType<Obj>()
          .where((f) => f['digest'] == exact)
          .firstOrNull;
      final lines = <String>[
        if (block != null)
          'Exact SHA-256 match · ${block['name']}'
        else if (row['text'] == raw)
          'Exact signed text match',
        if (event['promptSignature'] != null && tags.contains(marker(event)))
          'Fingerprint · ${marker(event)} / ${row['provider']}',
        if (ids.isNotEmpty &&
            (row['files'] as List).whereType<Obj>().any(
              (f) => ids.contains(artifactId(hash, f['digest'])),
            ))
          'Invisible artifact watermark · locator only',
        if (ids.contains(hash.substring(0, 24)) ||
            (tag is String && ids.contains(tag)))
          'Invisible watermark found · locator only',
      ];
      String? similar;
      if (block == null && raw != row['text'] && text.isNotEmpty) {
        if (target.length >= 3) {
          final hit = codeOverlap(
            shapes.putIfAbsent(hash, () => codeShapes(text)),
            target,
          );
          if (hit != null) {
            similar = similarity(hit, text);
            lines.add(similar);
          }
        }
        final w = words(text), a = foldWords(w);
        var covered = 0;
        final samples = <String>[];
        for (int k = 0; k <= a.length - 7; k++) {
          final j = index[a.sublist(k, k + 7).join(' ')];
          if (j == null) continue;
          var len = 7;
          while (k + len < a.length &&
              j + len < v.length &&
              a[k + len] == v[j + len]) {
            len++;
          }
          if (samples.length < 2) {
            final stop = len > 50 ? 50 : len;
            samples.add(
              'Record · ${text.substring(w[k].start, w[k + stop - 1].end)}\nSource · ${source.substring(sw[j].start, sw[j + stop - 1].end)}',
            );
          }
          k += len - 1;
          covered += len;
        }
        if (covered > 0)
          lines.add(
            '$covered of ${a.length} words matched.\n${samples.join('\n\n')}',
          );
      }
      report(
        r,
        i,
        lines,
        identical: block != null || raw == row['text'],
        similar: similar,
      );
    }
    final seen = <String>{};
    for (final version in projects.reversed) {
      final local = version.record.privateIndex?['shapes'] as Obj? ?? {};
      final lines = <String>[];
      var same = false;
      for (final f in version.files) {
        final key = f['digest'] as String;
        final identity = '${version.info['series']}/${f['name']}/$key';
        if (seen.contains(identity)) continue;
        if (key == exact) {
          lines.insert(0, 'Exact SHA-256 match · ${f['name']}');
          same = true;
        } else if (local[key] is Obj && target.length >= 3) {
          final hit = codeOverlap(
            (local[key] as Obj).cast<String, int>(),
            target,
          );
          if (hit == null) continue;
          lines.add('${f['name']} · ${similarity(hit)}');
        } else {
          continue;
        }
        seen.add(identity);
      }
      report(
        version.record,
        0,
        lines,
        identical: same,
        similar: same ? null : lines.firstOrNull,
      );
    }
    if (found == 0) log.writeln('No matches found within the scan limits.');
  }
  return '$matches matching record / source pairs · ${articles.length} sources · ${documents.length} signed entries · ${projects.length} project versions\n$log\nWatermarks can be moved or removed. Common code and phrases can match independently. Compare originals before drawing conclusions. These checks cannot establish copying, model training or authorship.';
}

bool isReport(Signed r) => r.first['license'] == 'Monitoring report';
Future<String> scan(List<Signed> records, String user) async {
  final problems = <String>[];
  Future<List<Obj>> trySource(bool oa) async {
    final label = oa ? 'OpenAI' : 'Anthropic';
    try {
      final rows = await sources(oa);
      if (rows.isEmpty) problems.add('$label had no readable articles.');
      return rows;
    } catch (_) {
      problems.add('$label unavailable.');
      return [];
    }
  }

  final data = (await Future.wait([
    trySource(true),
    trySource(false),
  ])).expand((x) => x).toList();
  String stack = '';
  if (user.isNotEmpty) {
    try {
      stack = await stackLookup(user);
    } catch (_) {
      problems.add('The Stack lookup unavailable for $user.');
    }
  }
  demand(
    data.isNotEmpty || stack.isNotEmpty,
    'No sources available. Try again later.',
  );
  return [
    now(),
    ...problems,
    if (stack.isNotEmpty) stack,
    if (data.isNotEmpty) compareText(records, data),
  ].join('\n\n');
}
