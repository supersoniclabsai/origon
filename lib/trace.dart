import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:markdown/markdown.dart' as md;

typedef Artifact = Map<String, dynamic>;

Artifact textArtifact(String name, String text) {
  final bytes = utf8.encode(text);
  return {
    'name': name,
    'bytes': bytes.length,
    'digest': sha256.convert(bytes).toString(),
  };
}

List<md.Node> markdownNodes(String text) {
  try {
    return md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      encodeHtml: false,
      withDefaultInlineSyntaxes: true,
    ).parseLines(text.replaceAll('\r\n', '\n').split('\n'));
  } catch (_) {
    return [md.Text(text)];
  }
}

String blockText(md.Element node) =>
    node.textContent.replaceFirst(RegExp(r'\n$'), '');

List<Artifact> answerArtifacts(String text) {
  final files = [textArtifact('response.txt', text)];
  void visit(List<md.Node> nodes) {
    for (final node in nodes.whereType<md.Element>()) {
      final children = node.children ?? const <md.Node>[];
      if (node.tag == 'pre') {
        final label = children
            .whereType<md.Element>()
            .firstOrNull
            ?.attributes['class'];
        final lang =
            RegExp(
              r'^language-([a-zA-Z0-9]{1,16})$',
            ).firstMatch(label ?? '')?[1] ??
            'txt';
        files.add(textArtifact('block-${files.length}.$lang', blockText(node)));
      } else {
        visit(children);
      }
    }
  }

  visit(markdownNodes(text));
  return files;
}

// A locator can be transplanted. It never authenticates the carrier.
final _locator = RegExp(r'^[a-f0-9]{24}$');
final _hidden = RegExp(r'\u2063\u2063([\ufe00-\ufe0f]{24})\u2063');
const _sync = ' \t\t \t \t\t  \t ';
final _trailing = RegExp(
  '$_sync'
  r'([ \t]{96})(?=\r?$)',
  multiLine: true,
);
String _hex(String s, int radix) =>
    BigInt.parse(s, radix: radix).toRadixString(16).padLeft(24, '0');
Set<String> locators(String value) => {
  for (final match in _hidden.allMatches(value))
    match[1]!.codeUnits.map((u) => (u - 0xfe00).toRadixString(16)).join(),
  for (final match in _trailing.allMatches(value))
    _hex(match[1]!.replaceAll(' ', '0').replaceAll('\t', '1'), 2),
};
String unmark(String value) =>
    value.replaceAll(_hidden, '').replaceAll(_trailing, '');

bool canMarkProse(String s) =>
    RegExp(r"^[\p{L}\p{M}\p{N} .,?!'’“”‘’…—–-]+$", unicode: true).hasMatch(s) &&
    RegExp(r'\p{L}{2,}', unicode: true).allMatches(s).take(5).length == 5 &&
    !RegExp(r'\S+\.\S+').hasMatch(s);

String hiddenMark(String id) {
  if (!_locator.hasMatch(id)) throw ArgumentError('Invalid locator.');
  return String.fromCharCodes([
    0x2063,
    0x2063,
    for (final c in id.split('')) 0xfe00 + int.parse(c, radix: 16),
    0x2063,
  ]);
}

String markProse(String value, String id) {
  if (!canMarkProse(value) || !_locator.hasMatch(id)) return value;
  final mark = hiddenMark(id);
  var count = 0;
  return value.replaceAllMapped(
    RegExp(r'(?<=\p{L}) +(?=\p{L})', unicode: true),
    (m) {
      final i = count++;
      return i % 48 == 0 && i < 384 ? '$mark${m[0]}' : m[0]!;
    },
  );
}

// For explicit review copies only. Never applied to files or the default clipboard.
String reviewCopy(String text, String id) {
  if (!_locator.hasMatch(id)) throw ArgumentError('Invalid locator.');
  final bits = BigInt.parse(id, radix: 16).toRadixString(2).padLeft(96, '0');
  final suffix = _sync + bits.replaceAll('0', ' ').replaceAll('1', '\t');
  var n = 0;
  return text.replaceAllMapped(RegExp(r'[^\r\n]+'), (m) {
    final line = m[0]!;
    return line.trim().isNotEmpty && (n++ % 8 == 0) ? line + suffix : line;
  });
}

const _keywords = {
  'class',
  'def',
  'const',
  'var',
  'let',
  'val',
  'final',
  'static',
  'import',
  'export',
  'if',
  'else',
  'elif',
  'for',
  'in',
  'of',
  'while',
  'do',
  'break',
  'continue',
  'case',
  'switch',
  'function',
  'fn',
  'func',
  'return',
  'throw',
  'try',
  'catch',
  'except',
  'finally',
  'new',
  'this',
  'async',
  'await',
  'yield',
  'null',
  'None',
  'true',
  'false',
  'True',
  'False',
  'and',
  'or',
  'not',
  'public',
  'private',
  'void',
  'int',
  'double',
  'bool',
  'float',
  'String',
  'struct',
  'match',
  'as',
  'is',
};
final _token = RegExp(
  r'''//[^\r\n]*|/\*[\s\S]*?\*/|#[^\r\n]*|"(?:\\.|[^"\\\r\n])*"|'(?:\\.|[^'\\\r\n])*'|[a-zA-Z_$][a-zA-Z_0-9$]*|[0-9]+(?:\.[0-9]+)?|===|!==|==|!=|<=|>=|=>|->|\+\+|--|&&|\|\||\+=|-=|\*=|/=|[^\s]''',
);
final _name = RegExp(r'^[a-zA-Z_$]');
final _op = RegExp(r'^[{}()\[\]=;:+*/<>%-]');
const _gram = 14, _window = 5;
typedef Shapes = Map<String, int>;

// Winnow local token patterns. Names are numbered afresh in every window
// so a fragment is comparable even when its declarations are missing.
String codeLines(String text, int token, int span) {
  int n = 0, start = 1, line = 1, offset = 0;
  for (final match in _token.allMatches(text)) {
    final t = match[0]!;
    if (t.startsWith('//') || t.startsWith('/*') || t.startsWith('#')) continue;
    line += '\n'.allMatches(text.substring(offset, match.start)).length;
    offset = match.start;
    if (++n == token) start = line;
    if (n == token + span - 1) break;
  }
  return start == line ? 'line $line' : 'lines $start–$line';
}

Shapes codeShapes(String text) {
  final tokens = <String>[];
  final names = <bool>[];
  final selected = <String, int>{};
  final recent = <String?>[];
  for (final match in _token.allMatches(text)) {
    final t = match[0]!;
    if (t.startsWith('//') || t.startsWith('/*') || t.startsWith('#')) continue;
    final c = t.codeUnitAt(0);
    tokens.add(
      c == 34 || c == 39
          ? '@str'
          : c >= 48 && c <= 57
          ? '@num'
          : t,
    );
    names.add(_name.hasMatch(t) && !_keywords.contains(t));
    if (tokens.length >= 32000) break;
  }
  for (var i = 0; i + _gram <= tokens.length; i++) {
    final ids = <String, int>{};
    final normalized = <String>[];
    var ops = 0;
    for (var j = i; j < i + _gram; j++) {
      final t = tokens[j];
      if (_op.hasMatch(t)) ops++;
      normalized.add(names[j] ? '@${ids.putIfAbsent(t, () => ids.length)}' : t);
    }
    recent.add(
      ops < 3 || ids.isEmpty
          ? null
          : sha256
                .convert(utf8.encode(normalized.join(' ')))
                .toString()
                .substring(0, 24),
    );
    if (recent.length < _window) continue;
    int? winner;
    for (var j = 0; j < recent.length; j++) {
      if (recent[j] != null &&
          (winner == null || recent[j]!.compareTo(recent[winner]!) <= 0))
        winner = j;
    }
    if (winner != null)
      selected.putIfAbsent(recent[winner]!, () => i - _window + 1 + winner!);
    recent.removeAt(0);
  }
  return selected;
}

typedef Overlap = ({int source, int sample, int count, int span});
Overlap? codeOverlap(Shapes source, Shapes sample) {
  if (source.length < 3 || sample.length < 3) return null;
  final runs = <int, ({int start, int end, int count})>{};
  Overlap? best;
  for (final e in source.entries) {
    final pos = sample[e.key];
    if (pos == null) continue;
    final delta = pos - e.value;
    final prior = runs[delta];
    final extend = prior != null && e.value - prior.end <= _gram + _window;
    final start = extend ? prior.start : e.value;
    final count = extend ? prior.count + 1 : 1;
    runs[delta] = (start: start, end: e.value, count: count);
    final span = e.value - start + _gram;
    if (count >= 3 && span >= 24 && span > (best?.span ?? 0)) {
      best = (
        source: start + 1,
        sample: start + delta + 1,
        count: count,
        span: span,
      );
    }
  }
  return best;
}
