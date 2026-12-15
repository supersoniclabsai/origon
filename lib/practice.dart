import 'dart:convert';

const ruleHeader = '\n\n[Origon workspace instructions]';
const _rules =
    '''For engineering work, follow the user's explicit requirements and the project's instructions. Otherwise choose a durable solution yourself. Fix the cause, keep interfaces small and reuse existing boundaries. Avoid speculative layers, temporary patches and unrelated rewrites.
Use clear names. Comment only non-obvious constraints or intent. Preserve required notices. Leave no quick fixes or deferred cleanup.
When behavior changes, update the relevant documentation in place. Cover one subject at a time. State each fact once. Link to the source. Use one action per step, real examples and a way to verify the result.
Add a regression test for a fix when possible. Use the project's formatting, lint and test commands where permitted. Report evidence, failures and what remains unverified. Never claim checks you did not run.''';

const reportPrefix = 'ORIGON_CHANGESET ';
const _report =
    '''Origon handles local commits. Do not stage, commit or change Git history yourself. For changes only, end the reply with one line in this exact format, outside code fences:
ORIGON_CHANGESET {"files":["src/file.ext"],"summary":"Fix the underlying issue","checks":"Describe actual verification","passed":true}
Replace examples with all and only files you changed, relative to the selected folder using forward slashes, an imperative title without private details, and actual checks. Set passed to false if checks failed, were skipped or work is incomplete. Omit the line if the user asks to leave changes uncommitted.''';

String withPractice(
  String text, {
  required bool local,
  required bool editing,
  required bool commit,
}) {
  final mode = !local
      ? ''
      : !editing
      ? 'Review only. Do not change files or Git state.'
      : 'Keep other work intact. Never push or publish changes.\n${commit ? _report : 'Leave changes uncommitted. Do not change Git state.'}';
  return '$text$ruleHeader\n$_rules${mode.isEmpty ? '' : '\n$mode'}\n[/Origon workspace instructions]';
}

bool asksToSkipGit(String message) => RegExp(
  r"\b(?:do not|don['’]?t|never|skip|without|no|avoid|n[aã]o|sem|evite)\b(?:\s+[\wÀ-ÿ-]+){0,4}\s+(?:commits?|committing|commit\w*|comitar?\w*|git|versionar)\b",
  caseSensitive: false,
).hasMatch(message);

class ChangeReport {
  final List<String> files;
  final String summary, checks, answer;
  final bool passed;
  const ChangeReport(
    this.files,
    this.summary,
    this.checks,
    this.passed,
    this.answer,
  );

  static ChangeReport? parse(String response) {
    final at = response.lastIndexOf('\n$reportPrefix');
    if (at < 0 || at + reportPrefix.length + 1 >= response.length) return null;
    final line = response.substring(at + reportPrefix.length + 1).trim();
    if (line.length > 16384 || line.contains('\n')) return null;
    try {
      final obj = jsonDecode(line);
      if (obj is! Map ||
          obj['files'] is! List ||
          obj['passed'] is! bool ||
          obj['checks'] is! String ||
          obj['summary'] is! String)
        return null;
      final paths = (obj['files'] as List).whereType<String>().toList();
      if (paths.isEmpty ||
          paths.length > 64 ||
          paths.toSet().length != obj['files'].length)
        return null;
      final title = (obj['summary'] as String).trim();
      if (title.isEmpty ||
          title.length > 120 ||
          RegExp(r'[\x00-\x1f\x7f]').hasMatch(title))
        return null;
      return ChangeReport(
        paths,
        title,
        (obj['checks'] as String).trim(),
        obj['passed'],
        response.substring(0, at).trimRight(),
      );
    } on FormatException {
      return null;
    }
  }
}
