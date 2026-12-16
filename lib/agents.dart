import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'engine.dart';
import 'brain.dart';

const agents = {
  'Codex': 'codex',
  'Claude Code': 'claude',
  'Antigravity': 'agy',
  'Gemini CLI': 'gemini',
  'OpenCode': 'opencode',
};
const models = {
  'OpenAI API': 'gpt-6-luna',
  'Anthropic API': 'claude-sonnet-4-6',
  'Google API': 'gemini-2.5-flash',
  'OpenCode Console': '',
  'OpenCode Go': '',
  'Ollama': 'llama3.2',
};
const logins = {
  'Codex': 'codex login',
  'Claude Code': 'claude auth login',
  'Gemini CLI': 'gemini',
  'Antigravity': 'agy',
  'OpenCode': 'opencode auth login',
};
List<String> executableDirs() {
  final e = Platform.environment, home = e['HOME'] ?? e['USERPROFILE'] ?? '';
  return {
    ...?e['PATH']?.split(Platform.isWindows ? ';' : ':'),
    if (Platform.isMacOS) ...[
      '/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS',
      '/Applications/Codex.app/Contents/Resources',
      '/opt/homebrew/bin',
    ],
    if (!Platform.isWindows) ...['/usr/local/bin', '/usr/bin', '/bin'],
    if (Platform.isWindows && e['APPDATA'] != null)
      p.join(e['APPDATA']!, 'npm'),
    p.join(home, '.local', 'bin'),
    p.join(home, '.opencode', 'bin'),
    p.join(home, '.antigravity', 'antigravity', 'bin'),
    p.join(home, '.bun', 'bin'),
  }.where(p.isAbsolute).toList();
}

String? findTool(String tool) {
  for (final dir in executableDirs()) {
    for (final s in Platform.isWindows ? ['.exe', '.cmd'] : ['']) {
      final file = File(p.join(dir, tool + s));
      if (file.existsSync() &&
          (Platform.isWindows || (file.statSync().mode & 73) != 0))
        return file.path;
    }
  }
  return null;
}

class Job {
  final String agent, folder;
  final bool edit;
  Process? proc;
  bool canceled = false;
  HttpClient? client;
  String status = 'Starting';
  Job(this.agent, this.folder, this.edit);
  void stop() {
    canceled = true;
    proc?.kill();
    client?.close(force: true);
  }
}

List<String> argumentsFor(String provider, bool edits) {
  return switch (provider) {
    'Codex' => [
      'exec',
      '--sandbox',
      edits ? 'workspace-write' : 'read-only',
      '--skip-git-repo-check',
      '--ephemeral',
      '-',
    ],
    'Claude Code' => [
      '-p',
      '--output-format',
      'text',
      '--permission-mode',
      edits ? 'default' : 'plan',
      if (!edits) ...['--tools', 'Read,Glob,Grep'],
    ],
    'Antigravity' => [
      '--input-format',
      'stream-json',
      '--output-format',
      'stream-json',
    ],
    'Gemini CLI' => [
      '-p',
      'Review the request supplied on standard input.',
      '--approval-mode',
      edits ? 'default' : 'plan',
      '--output-format',
      'text',
    ],
    'OpenCode' => ['run', '--agent', edits ? 'build' : 'plan'],
    _ => throw const Notice('Unknown agent.'),
  };
}

List<Obj> messages(Signed r) {
  if (contextOf(r.rows.last)['packed'] == true)
    return [
      {'role': 'user', 'content': wire(r.events.last, r.pub)},
    ];
  return [
    for (final (i, e) in r.events.indexed)
      {'role': i.isEven ? 'user' : 'assistant', 'content': wire(e, r.pub)},
  ];
}

String asContext(Signed r) {
  if (contextOf(r.rows.last)['packed'] == true)
    return wire(r.events.last, r.pub);
  final history = r.events
      .take(r.events.length - 1)
      .map((e) => e['payload'])
      .map((raw) => jsonDecode(raw) as Obj)
      .map((o) => '${o["type"]}\n${o["text"]}')
      .join('\n\n');
  return (history.isEmpty
          ? ''
          : 'Conversation history\n$history\n\nCurrent request\n') +
      wire(r.events.last, r.pub);
}

Future<String> localRun(String path, String prompt, Job job) async {
  final args = argumentsFor(job.agent, job.edit);
  if (job.canceled) throw const Notice('Stopped.');
  final process = await Process.start(
    path,
    args,
    workingDirectory: job.folder,
    runInShell: false,
    environment: {
      'PATH': executableDirs().join(Platform.isWindows ? ';' : ':'),
    },
  );
  job.proc = process;
  if (job.canceled) process.kill();
  final input = job.agent == 'Antigravity'
      ? jsonEncode({
          'event': 'user',
          'message': {'content': prompt},
        })
      : prompt;
  final stderr = process.stderr.drain<void>();
  final stdout = process.stdout.transform(utf8.decoder).join();
  try {
    process.stdin.writeln(input);
    await process.stdin.close();
    final code = await process.exitCode.timeout(
      const Duration(minutes: 30),
      onTimeout: () {
        process.kill();
        throw const Notice('Run timed out.');
      },
    );
    final out = (await stdout).replaceFirst(RegExp(r'\r?\n$'), '');
    await stderr;
    demand(
      !job.canceled,
      'Run stopped. The signed request is still available.',
    );
    demand(
      code == 0,
      '${job.agent} exited with code $code. Check your CLI login, workspace trust and account limits in Terminal.',
    );
    if (job.agent == 'Antigravity') {
      for (final line in const LineSplitter().convert(out).reversed) {
        final obj = jsonDecode(line);
        if (obj['event'] == 'result') {
          final res = obj['result'];
          demand(
            res['status'] != 'ERROR',
            'Antigravity could not complete the task.',
          );
          return res['response'] as String;
        }
      }
      throw const Notice('The CLI did not return a final result.');
    }
    demand(
      out.isNotEmpty,
      'No final response. Verify that your agent is signed in.',
    );
    return out;
  } finally {
    job.proc = null;
  }
}

Future<(List<int>, HttpHeaders)> fetch(
  String url, {
  HttpClient? transport,
  List<int>? data,
  Map<String, String> headers = const {},
  int timeout = 25,
  int limit = 14000000,
}) async {
  final client = transport ?? HttpClient();
  try {
    client.connectionTimeout = Duration(seconds: timeout);
    final req = await client.openUrl(
      data == null ? 'GET' : 'POST',
      Uri.parse(url),
    );
    req.followRedirects = false;
    headers.forEach((k, v) => req.headers.set(k, v));
    if (data != null) {
      req.contentLength = data.length;
      req.add(data);
    }
    final resp = await req.close().timeout(Duration(seconds: timeout));
    if (resp.statusCode == 402)
      throw const Notice(
        'Not enough Origon credits. No other account was charged.',
      );
    if (resp.statusCode == 409)
      throw const Notice(
        'This request was already submitted. Check the ledger before starting another run.',
      );
    demand(
      resp.statusCode >= 200 && resp.statusCode < 300,
      'HTTP ${resp.statusCode}. Check the service, model and access settings.',
    );
    final bytes = <int>[];
    await for (final chunk in resp.timeout(Duration(seconds: timeout))) {
      demand(
        bytes.length + chunk.length <= limit,
        'The response is too large.',
      );
      bytes.addAll(chunk);
    }
    return (bytes, resp.headers);
  } finally {
    client.close(force: true);
  }
}

void checkRoute(String provider, bool ollamaOnly) {
  demand(
    !ollamaOnly || provider == 'Ollama',
    'Ollama only is on. Start a local chat or change Settings.',
  );
}

void checkLocalModel(String model, Obj info) {
  final metadata = info['model_info'];
  demand(
    !model.toLowerCase().contains('cloud') &&
        !info.containsKey('remote_host') &&
        !info.containsKey('remote_model') &&
        metadata is Obj &&
        metadata.isNotEmpty &&
        (metadata['general.architecture'] ?? '').toString().isNotEmpty &&
        RegExp(
          r'^FROM\s+(?:/|[A-Za-z]:[\\/])[^\r\n]*[\\/]blobs[\\/]sha256-[a-f0-9]{64}\s*$',
          multiLine: true,
        ).hasMatch(info['modelfile']?.toString() ?? ''),
    'Cannot confirm local Ollama weights. Choose a downloaded model and disable Ollama cloud.',
  );
}

Future<(String, String, String)> remote(
  Signed record,
  Job job,
  String key, {
  bool ollamaOnly = false,
}) async {
  checkRoute(job.agent, ollamaOnly);
  final name = job.agent, model = record.first['model'] as String;
  final msgs = messages(record);
  Obj request = {'model': model, 'messages': msgs};
  final headers = {'Content-Type': 'application/json'};
  late String url;
  switch (name) {
    case 'OpenAI API':
      url = 'https://api.openai.com/v1/responses';
      headers['Authorization'] = 'Bearer $key';
      request = {'model': model, 'input': msgs, 'store': false};
      break;
    case 'Anthropic API':
      url = 'https://api.anthropic.com/v1/messages';
      headers['x-api-key'] = key;
      headers['anthropic-version'] = '2023-06-01';
      request['max_tokens'] = 4096;
      break;
    case 'Google API':
      demand(
        RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(model),
        'Enter a Gemini model ID.',
      );
      url =
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent';
      headers['x-goog-api-key'] = key;
      request = {
        'contents': msgs
            .map(
              (m) => {
                'role': m['role'] == 'user' ? 'user' : 'model',
                'parts': [
                  {'text': m['content']},
                ],
              },
            )
            .toList(),
      };
      break;
    case 'OpenCode Go':
    case 'OpenCode Console':
      url =
          'https://opencode.ai/inference${name == 'OpenCode Go' ? '/go' : ''}/openai/v1/chat/completions';
      headers['Authorization'] = 'Bearer $key';
      break;
    case 'Ollama':
      url = 'http://127.0.0.1:11434/api/chat';
      request['stream'] = false;
      break;
    default:
      throw const Notice('Unknown provider.');
  }
  if (ollamaOnly) {
    job.client = HttpClient()..findProxy = (_) => 'DIRECT';
    final (info, _) = await fetch(
      'http://127.0.0.1:11434/api/show',
      transport: job.client,
      headers: headers,
      data: utf8.encode(jsonEncode({'model': model})),
      timeout: 10,
    );
    checkLocalModel(model, jsonDecode(utf8.decode(info)));
    demand(!job.canceled, 'Run stopped.');
  }
  job.client = HttpClient();
  if (name == 'Ollama') job.client!.findProxy = (_) => 'DIRECT';
  final (bytes, h) = await fetch(
    url,
    transport: job.client,
    headers: headers,
    data: utf8.encode(jsonEncode(request)),
    timeout: 180,
  );
  final Obj body = jsonDecode(utf8.decode(bytes));
  final String text = switch (name) {
    'OpenAI API' => [
      for (final m in body['output'])
        if (m['type'] == 'message')
          for (final block in m['content'])
            block['text'] ?? block['refusal'] ?? '',
    ].join('\n'),
    'Anthropic API' => [
      for (final b in body['content'])
        if (b['type'] == 'text') b['text'],
    ].join('\n'),
    'Google API' => [
      for (final v in body['candidates'].first['content']['parts'])
        if (v['thought'] != true) v['text'] ?? '',
    ].join('\n'),
    'Ollama' => body['message']['content'],
    _ => body['choices'].first['message']['content'],
  };
  demand(text.trim().isNotEmpty, 'The model did not return text.');
  return (
    text,
    h.value('x-request-id') ?? h.value('request-id') ?? '',
    (body['id'] ?? body['responseId'] ?? '').toString(),
  );
}

Future<Signed> timestamp(Vault vault, Signed r, {String? hash}) async {
  final selected = hash ?? r.hash;
  final event = r.events.firstWhere((e) => e['hash'] == selected);
  if (r.dates.containsKey(selected)) return r;
  final token = vault.generation;
  final tsq = [
    0x30,
    0x39,
    2,
    1,
    1,
    0x30,
    0x31,
    0x30,
    0x0d,
    6,
    9,
    0x60,
    0x86,
    0x48,
    1,
    0x65,
    3,
    4,
    2,
    1,
    5,
    0,
    4,
    0x20,
    ...imprint(event),
    1,
    1,
    255,
  ];
  final (resp, _) = await fetch(
    'https://freetsa.org/tsr',
    data: tsq,
    headers: {'Content-Type': 'application/timestamp-query'},
    limit: 65536,
    timeout: 12,
  );
  return vault.applyStamp(r.id, selected, resp, token);
}

Future<Obj> creditCall(
  String host,
  String token, {
  Signed? record,
  Job? job,
}) async {
  final url = Uri.parse(host);
  demand(
    (url.scheme == 'https' ||
            url.scheme == 'http' && url.host == '127.0.0.1') &&
        url.userInfo.isEmpty &&
        url.hasAuthority &&
        (url.path.isEmpty || url.path == '/') &&
        !url.hasQuery &&
        !url.hasFragment,
    'Use an HTTPS origin or http://127.0.0.1:8771 for the offline pilot.',
  );
  demand(token.trim().isNotEmpty, 'Enter your Origon access token.');
  final headers = {
    'Authorization': 'Bearer $token',
    'Content-Type': 'application/json',
  };
  job?.client = HttpClient();
  final (data, _) = await fetch(
    '${url.origin}/v1/${record == null ? 'balance' : 'run'}',
    transport: job?.client,
    headers: headers,
    timeout: 150,
    data: record == null
        ? null
        : utf8.encode(
            jsonEncode({
              'id': record.hash,
              'messages': messages(record),
              'model': record.first['model'],
            }),
          ),
  );
  return jsonDecode(utf8.decode(data));
}
