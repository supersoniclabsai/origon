import 'dart:async';
import 'dart:convert';
import 'package:unorm_dart/unorm_dart.dart' as norm;
import 'agents.dart';
import 'engine.dart';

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
      final body = RegExp(r'<p(?:\s[^>]*)?>(.*?)</p>', dotAll: true)
          .allMatches(html)
          .take(400)
          .map((m) => clean(m[1]!))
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
String compareText(List<Signed> records, List<Obj> articles) {
  final log = StringBuffer();
  final documents = [
    for (final r in records)
      if (!isReport(r))
        for (final (i, e) in r.rows.indexed)
          if (e['text'].toString().trim().isNotEmpty) (r, i, words(e['text'])),
  ];
  final folded = documents.map((x) => foldWords(x.$3)).toList();
  int matches = 0;
  for (final article in articles) {
    final source = article['text'] as String;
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
    int found = 0;
    for (final (n, (r, i, w)) in documents.indexed) {
      final a = folded[n], row = r.rows[i], event = r.events[i];
      final markerMatch =
          event['promptSignature'] != null && tags.contains(marker(event));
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
        if (samples.length < 4) {
          final stop = len > 80 ? 80 : len;
          samples.add(
            'Record · ${(row['text'] as String).substring(w[k].start, w[k + stop - 1].end)}\nSource · ${source.substring(sw[j].start, sw[j + stop - 1].end)}',
          );
        }
        k += len - 1;
        covered += len;
      }
      if (covered > 0 || markerMatch) {
        found++;
        matches++;
        log.writeln('\n${r.title} · ${row['type']} ${i + 1} · ${row['date']}');
        if (markerMatch)
          log.writeln('Fingerprint · ${marker(event)} / ${row['provider']}');
        if (covered > 0)
          log.writeln(
            '$covered of ${a.length} words matched. Up to four samples follow.\n${samples.join('\n\n')}',
          );
      }
    }
    if (found == 0) log.writeln('No matching passages or markers.');
  }
  return '$matches matching event / source pairs · ${articles.length} sources · ${documents.length} signed entries\n$log\nMarkers can be copied. Matching seven consecutive words is a lead, not proof of copying or training. Translations and paraphrases can be missed.';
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
