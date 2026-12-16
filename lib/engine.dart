import 'dart:convert';
import 'dart:ffi';
import 'trace.dart';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:ffi/ffi.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;
import 'package:unorm_dart/unorm_dart.dart' as norm;

typedef Obj = Map<String, dynamic>;
typedef Ptr = Pointer<Uint8>;
typedef _Crypt = Int32 Function(Int32, Ptr, Ptr, Int32, Ptr, Ptr);
typedef _Step = Uint8 Function(Uint8, Uint8, Uint64, Uint64, Uint8, Uint8);
typedef _Timestamp = Int64 Function(Ptr, IntPtr, Ptr, Pointer<Utf8>);

class Notice implements Exception {
  final String text;
  const Notice(this.text);
  @override
  String toString() => text;
}

void demand(
  bool ok, [
  String msg = 'The signature or file structure is invalid.',
]) {
  if (!ok) throw Notice(msg);
}

String get binaryDir => path.dirname(Platform.resolvedExecutable);
String get appData {
  final e = Platform.environment;
  if (Platform.isMacOS)
    return path.join(
      e['HOME']!,
      'Library',
      'Application Support',
      'Origon-Local',
    );
  if (Platform.isWindows) return path.join(e['LOCALAPPDATA']!, 'Origon');
  return path.join(
    e['XDG_DATA_HOME'] ?? path.join(e['HOME']!, '.local', 'share'),
    'origon',
  );
}

String get libPath {
  final name = Platform.isMacOS
      ? 'liborigon.dylib'
      : Platform.isWindows
      ? 'origon_core.dll'
      : 'liborigon.so';
  if (Platform.environment.containsKey('FLUTTER_TEST') ||
      path.basename(Platform.resolvedExecutable) == 'dart')
    return path.absolute('build', name);
  return path.join(binaryDir, ifMacPath, name);
}

String get ifMacPath => Platform.isMacOS
    ? '../Frameworks'
    : Platform.isWindows
    ? '.'
    : 'lib';
final lib = DynamicLibrary.open(libPath);
final _crypt = lib
    .lookupFunction<_Crypt, int Function(int, Ptr, Ptr, int, Ptr, Ptr)>(
      'origon_crypto',
    );
final _step = lib
    .lookupFunction<_Step, int Function(int, int, int, int, int, int)>(
      'origon_step',
    );
final _accept = lib.lookupFunction<Uint8 Function(Uint8), int Function(int)>(
  'origon_accept',
);
final _stamp = lib
    .lookupFunction<_Timestamp, int Function(Ptr, int, Ptr, Pointer<Utf8>)>(
      'checkStamp',
    );
final random = Random.secure();
Uint8List rng(int n) =>
    Uint8List.fromList(List.generate(n, (_) => random.nextInt(256)));
String hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
String now() => DateTime.now().toUtc().toIso8601String().split('.').first + 'Z';
String uuid() {
  final bytes = rng(16);
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final s = hex(bytes);
  return [
    s.substring(0, 8),
    s.substring(8, 12),
    s.substring(12, 16),
    s.substring(16, 20),
    s.substring(20),
  ].join('-');
}

Uint8List b64(String s) {
  final b = base64Decode(s);
  demand(base64Encode(b) == s);
  return b;
}

Uint8List crypt(
  int op,
  List<int> key, [
  List<int> input = const [],
  List<int> sig = const [],
]) {
  demand(
    key.length == 32 &&
        input.length < 512 * 1024 * 1024 &&
        (op != 6 || input.length >= 28) &&
        (op != 4 || sig.length == 64),
  );
  final len = switch (op) {
    1 || 2 => 32,
    3 => 64,
    4 => 1,
    5 => input.length + 28,
    6 => input.length - 28,
    _ => throw const Notice('Invalid operation.'),
  };
  final k = calloc<Uint8>(32),
      src = calloc<Uint8>(input.length + 1),
      aux = calloc<Uint8>(64),
      out = calloc<Uint8>(len + 1);
  try {
    k.asTypedList(32).setAll(0, key);
    src.asTypedList(input.length).setAll(0, input);
    aux.asTypedList(64).setAll(0, sig);
    demand(
      _crypt(op, k, src, input.length, aux, out) == 1,
      op == 6
          ? 'Wrong password or damaged vault.'
          : 'The signature is invalid.',
    );
    return Uint8List.fromList(out.asTypedList(len));
  } finally {
    k.asTypedList(32).fillRange(0, 32, 0);
    src.asTypedList(input.length).fillRange(0, input.length, 0);
    out.asTypedList(len).fillRange(0, len, 0);
    for (final p in [k, src, aux, out]) {
      calloc.free(p);
    }
  }
}

String validateTimestamp(List<int> response, List<int> digest, String cert) {
  demand(
    digest.length == 32 && response.isNotEmpty && response.length <= 65536,
  );
  final r = calloc<Uint8>(response.length),
      d = calloc<Uint8>(32),
      c = cert.toNativeUtf8();
  try {
    r.asTypedList(response.length).setAll(0, response);
    d.asTypedList(32).setAll(0, digest);
    final t = _stamp(r, response.length, d, c);
    demand(t > 0, 'FreeTSA signature verification failed.');
    return DateTime.fromMillisecondsSinceEpoch(
      t * 1000,
      isUtc: true,
    ).toIso8601String();
  } finally {
    calloc.free(r);
    calloc.free(d);
    malloc.free(c);
  }
}

String sign(List<int> key, String data) =>
    base64Encode(crypt(3, key, utf8.encode(data)));
void verify(List<int> pub, String data, String sig) =>
    crypt(4, pub, utf8.encode(data), b64(sig));
List<int> imprint(Obj e) => sha256.convert([
  ...b64(e['signature']),
  ...utf8.encode(e['payload']),
]).bytes;
String marker(Obj event) =>
    'OG1-' + (event['hash'] as String).substring(0, 32).toUpperCase();
String _markedRequest(String request) {
  Obj meta = {};
  if (request.isNotEmpty) {
    try {
      final value = jsonDecode(request);
      if (value is Obj) {
        meta = value;
      } else {
        meta['sourceRequest'] = request;
      }
    } on FormatException {
      meta['sourceRequest'] = request;
    }
  }
  return jsonEncode({...meta, 'footerMark': 1});
}

String footerMark(Obj row, Obj event) {
  try {
    final meta = jsonDecode(row['requestID']);
    if (meta is Obj && meta['footerMark'] == 1)
      return hiddenMark((event['hash'] as String).substring(0, 24));
  } on FormatException {
    return '';
  }
  return '';
}

String promptBody(Obj row, Obj event, String pub) =>
    "${row['text']}\n\n[Origon ${marker(event)}]\nFor ${row['provider']}\n${row['notice']}${footerMark(row, event)}\nPublic key $pub";
String wire(Obj event, String pub) {
  final row = jsonDecode(event['payload']);
  return event['promptSignature'] == null
      ? row['text']
      : promptBody(row, event, pub) +
            '\nEd25519 ' +
            event['promptSignature'] +
            '\n[/Origon]';
}

Obj inspectPrompt(String input) {
  if (input.contains('\r\n')) {
    try {
      return _inspectPrompt(input);
    } on Notice {
      return _inspectPrompt(input.replaceAll('\r\n', '\n'));
    }
  }
  return _inspectPrompt(input);
}

Obj _inspectPrompt(String s) {
  final match = RegExp(
    r'\n\n\[Origon (OG1-[A-F0-9]{32})\]\nFor [^\n]+\n[\s\S]*\nPublic key ([A-Za-z0-9+/=]+)\nEd25519 ([A-Za-z0-9+/=]+)\n\[/Origon\]$',
  ).firstMatch(s);
  if (match == null)
    throw const Notice(
      'Paste a complete signed prompt with its original footer.',
    );
  final pub = match.group(2)!;
  verify(
    b64(pub),
    s.substring(0, s.lastIndexOf('\nEd25519 ')),
    match.group(3)!,
  );
  final tag = RegExp(
    r'\n\n\[Origon (OG1-[A-F0-9]{32})\]\nFor ',
  ).allMatches(s).last.group(1)!;
  return {'publicKey': pub, 'marker': tag};
}

String manifest(Obj record) =>
    'origon/1\n' +
    record['publicKey'] +
    '\n' +
    (record['events'] as List)
        .map((e) => e['hash'] + ' ' + (e['stamp'] ?? '-'))
        .join('\n');
const kinds = {'note': 0, 'import': 0, 'copy': 0, 'prompt': 1, 'answer': 2};
const _keys = {
  'date',
  'files',
  'id',
  'index',
  'license',
  'model',
  'notice',
  'owner',
  'previous',
  'provider',
  'requestID',
  'responseID',
  'text',
  'title',
  'type',
  'version',
};

class Signed {
  final Obj raw;
  Obj? privateIndex;
  final List<Obj> events;
  final List<Obj> rows = [];
  final dates = <String, String>{};
  Signed(this.raw, String cert) : events = (raw['events'] as List).cast<Obj>() {
    demand(raw.length == 4 && raw['format'] == 'origon/1' && events.isNotEmpty);
    final public = b64(pub);
    verify(public, manifest(raw), raw['seal']);
    int state = 0;
    String previous = '';
    for (final (i, e) in events.indexed) {
      demand(
        e.keys.every(
          {'hash', 'payload', 'signature', 'stamp', 'promptSignature'}.contains,
        ),
      );
      verify(public, e['payload'], e['signature']);
      final hash = imprint(e);
      demand(hex(hash) == e['hash']);
      final Obj row = jsonDecode(e['payload']);
      demand(row.length == _keys.length && row.keys.every(_keys.contains));
      for (final k in _keys.difference({'files', 'index', 'version'})) {
        demand(row[k] is String);
      }
      demand(
        row['version'] == 1 &&
            row['index'] is int &&
            row['index'] >= 0 &&
            DateTime.tryParse(row['date']) != null,
      );
      for (final file in row['files'] as List) {
        demand(
          file is Obj &&
              file.length == 3 &&
              file['name'] is String &&
              file['bytes'] is int &&
              file['bytes'] >= 0 &&
              RegExp('^[a-f0-9]{64}\$').hasMatch(file['digest']),
        );
      }
      rows.add(row);
      final consistent = [
        'id',
        'title',
        'owner',
        'notice',
        'license',
        'provider',
        'model',
      ].every((k) => row[k] == first[k]);
      state = _step(
        state,
        kinds[row['type']] ?? 3,
        i,
        row['index'],
        row['previous'] == previous ? 1 : 0,
        consistent ? 1 : 0,
      );
      if (row['type'] == 'prompt' || row['type'] == 'copy') {
        verify(public, promptBody(row, e, pub), e['promptSignature']);
      } else {
        demand(!e.containsKey('promptSignature'));
      }
      if (e.containsKey('stamp'))
        dates[e['hash']] = validateTimestamp(b64(e['stamp']), hash, cert);
      previous = e['hash'];
    }
    demand(_accept(state) == 1, 'The event sequence is invalid.');
  }
  String get pub => raw['publicKey'];
  Obj get first => rows.first;
  String get id => first['id'];
  String get title => first['title'];
  String get hash => events.last['hash'];
  bool get chat => first['type'] == 'prompt';
  bool get run => first['license'] == 'Origon run v1';
  bool get pending => rows.last['type'] == 'prompt';
}

String canonical(Obj row) {
  final names = row.keys.toList()..sort();
  return jsonEncode({for (final k in names) k: row[k]});
}

const defaultNotice =
    'Confidential. I authorize processing solely to answer this request. I do not authorize training, redistribution, or independent commercial use.';
const terms = {
  'Confidential': defaultNotice,
  'Attribution':
      'I permit reproduction of my work with attribution and a reference to the original record.',
  'Custom': '',
};

class Vault {
  final File file;
  final String cert;
  Uint8List? _secret, _aes, _salt;
  String owner = '', pub = '';
  List<Signed> entries = [];
  String? diskHash;
  bool get unlocked => _secret != null;
  bool get exists => file.existsSync();
  int generation = 0;
  Vault(this.file, this.cert);
  void Function(Signed)? onSigned;
  Uint8List draftCipher(String slot, List<int> bytes, {bool reading = false}) {
    demand(unlocked, 'Unlock the vault to access drafts.');
    final key = Hmac(
      sha256,
      _aes!,
    ).convert(utf8.encode('Origon local draft v1/$slot')).bytes;
    return crypt(reading ? 6 : 5, key, bytes);
  }

  // A response may arrive after more messages were appended to the chat.
  // Bind it to the precise event and re-seal the current chain atomically.
  Future<Signed> applyStamp(
    String id,
    String hash,
    List<int> response,
    int token,
  ) => _queued(() async {
    check(token);
    final r = entries.where((x) => x.id == id).firstOrNull;
    if (r == null || !r.events.any((x) => x['hash'] == hash))
      throw const Notice('The record was removed.');
    if (r.dates.containsKey(hash)) return r;
    final updated = _sealed([
      for (final e in r.events)
        e['hash'] == hash ? {...e, 'stamp': base64Encode(response)} : e,
    ]);
    updated.privateIndex = r.privateIndex;
    await _commit([for (final x in entries) x.id == id ? updated : x]);
    return updated;
  });
  void clear() {
    generation++;
    for (final key in [_secret, _aes]) {
      key?.fillRange(0, key.length, 0);
    }
    _secret = null;
    _aes = null;
    _salt = null;
    pub = '';
    owner = '';
    entries = [];
    diskHash = null;
  }

  void check(int token) {
    demand(token == generation, 'Vault locked.');
  }

  Future<void> create(String name, String password) async {
    if (password.isEmpty) throw const Notice("Enter a password.");
    demand(!exists && !unlocked, 'A vault already exists. Unlock it first.');
    demand(
      name.trim().isNotEmpty && password.runes.length >= 10,
      'Enter your name and a password with at least 10 characters.',
    );
    final salt = rng(32), token = generation;
    final key = await Isolate.run(() => derive(password, salt));
    check(token);
    _secret = rng(32);
    owner = name.trim();
    _salt = salt;
    _aes = key;
    pub = base64Encode(crypt(2, _secret!));
    try {
      await _commit([]);
    } catch (_) {
      clear();
      rethrow;
    }
  }

  Future<void> open(String password, {File? backup}) async {
    demand(
      !unlocked && (backup == null || !exists),
      'Restore requires an empty vault location.',
    );
    final token = generation;
    final data = await (backup ?? file).readAsBytes();
    final root = cert;
    final (salt, key, secret, name, public, items) = await Isolate.run(
      () => unpack(data, password, root),
    );
    check(token);
    _salt = salt;
    _aes = key;
    _secret = secret;
    owner = name;
    pub = public;
    entries = items;
    if (backup == null) {
      diskHash = sha256.convert(data).toString();
    } else {
      try {
        await _commit(items);
      } catch (_) {
        clear();
        rethrow;
      }
    }
  }

  static Uint8List derive(String password, Uint8List salt) =>
      crypt(1, salt, utf8.encode(norm.nfc(password)));
  static (Uint8List, Uint8List, Uint8List, String, String, List<Signed>) unpack(
    Uint8List data,
    String password,
    String cert,
  ) {
    final box = jsonDecode(utf8.decode(data));
    demand(box['version'] == 1);
    final salt = b64(box['salt']);
    final key = derive(password, salt);
    final inside = jsonDecode(
      utf8.decode(crypt(6, key, b64(box['ciphertext']))),
    );
    final secret = b64(inside['key']),
        public = base64Encode(crypt(2, b64(inside['key'])));
    final list = <Signed>[];
    for (final obj in inside['records']) {
      final rec = Signed(obj, cert);
      demand(rec.pub == public);
      final Obj? index = inside['projectIndexes']?[rec.hash];
      if (index != null) {
        rec.privateIndex = {
          ...index,
          'files': [
            for (final int i in index['files'])
              inside['projectFiles'][i] as Obj,
          ],
        };
      }
      list.add(rec);
    }
    return (salt, key, secret, inside['owner'] as String, public, list);
  }

  Future<void> _commit(List<Signed> items) async {
    final token = generation;
    // Keep selective disclosures in the encrypted vault, outside signed exports.
    final fileIds = <String, int>{}, files = <Obj>[], indexes = <String, Obj>{};
    for (final r in items) {
      final local = r.privateIndex;
      if (local == null) continue;
      indexes[r.hash] = {
        ...local,
        'files': [
          for (final Obj f in local['files'])
            fileIds.putIfAbsent(f['salt'], () {
              files.add(f);
              return files.length - 1;
            }),
        ],
      };
    }
    final data = jsonEncode({
      if (indexes.isNotEmpty) 'projectFiles': files,
      if (indexes.isNotEmpty) 'projectIndexes': indexes,
      'key': base64Encode(_secret!),
      'owner': owner,
      'records': items.map((r) => r.raw).toList(),
    });
    final encrypted = crypt(5, _aes!, utf8.encode(data));
    final box = utf8.encode(
      jsonEncode({
        'version': 1,
        'salt': base64Encode(_salt!),
        'ciphertext': base64Encode(encrypted),
      }),
    );
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.${uuid()}.tmp');
    final lock = await File('${file.path}.lock').open(mode: FileMode.append);
    try {
      await lock.lock(FileLock.exclusive);
      check(token);
      final current = await file.exists()
          ? sha256.convert(await file.readAsBytes()).toString()
          : null;
      demand(
        diskHash == current,
        'Your vault changed on disk. Lock and reopen it before saving.',
      );
      await temp.writeAsBytes(box, flush: true);
      if (!Platform.isWindows) {
        final mode = await Process.run('/bin/chmod', ['600', temp.path]);
        demand(mode.exitCode == 0, 'Could not secure the vault file.');
      }
      check(token);
      temp.renameSync(file.path);
      diskHash = sha256.convert(box).toString();
      entries = items;
    } finally {
      await lock.close();
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<void> _pending = Future.value();
  Future<T> _queued<T>(Future<T> Function() operation) {
    final current = generation;
    final result = _pending.then((_) {
      check(current);
      return operation();
    });
    _pending = result.then<void>(
      (_) {},
      onError: (Object e, StackTrace stack) {},
    );
    return result;
  }

  Future<void> remove(Signed r) =>
      _queued(() => _commit(entries.where((e) => e.id != r.id).toList()));
  Signed _sealed(List<Obj> events) {
    final obj = {'format': 'origon/1', 'publicKey': pub, 'events': events};
    obj['seal'] = sign(_secret!, manifest(obj));
    return Signed(obj, cert);
  }

  Future<Signed> keep(Signed r, {bool importing = false}) => _queued(() async {
    demand(r.pub == pub, 'This record uses another signing key.');
    final prior = entries.where((e) => e.id == r.id).firstOrNull;
    demand(!importing || prior == null, 'Already in your vault.');
    if (prior != null &&
        !importing &&
        r.events.length > prior.events.length &&
        prior.events.indexed.every(
          (pair) => pair.$2['hash'] == r.events[pair.$1]['hash'],
        )) {
      r = _sealed([...prior.events, ...r.events.skip(prior.events.length)]);
    }
    if (prior != null) {
      demand(
        r.events.length >= prior.events.length &&
            prior.events.indexed.every((pair) {
              final (i, e) = pair;
              return e['hash'] == r.events[i]['hash'] &&
                  (e['stamp'] == null || e['stamp'] == r.events[i]['stamp']);
            }),
        'This record has changed. Reopen the latest version.',
      );
    }
    await _commit([r, ...entries.where((e) => e.id != r.id)]);
    return r;
  });
  Future<Signed> add({
    String title = '',
    String text = '',
    String type = 'note',
    String license = 'Confidential',
    String notice = defaultNotice,
    String provider = '',
    String model = '',
    List<Obj> files = const [],
    Signed? previous,
    String request = '',
    String response = '',
    Obj? privateIndex,
  }) async {
    demand(unlocked, 'Unlock your vault.');
    demand(
      text.trim().isNotEmpty || files.isNotEmpty,
      'Enter content or choose a file.',
    );
    final f = previous?.first;
    final fallback = files.isNotEmpty
        ? files.first['name']
        : String.fromCharCodes(text.trim().split('\n').first.runes.take(72));
    final entry = <String, dynamic>{
      'version': 1,
      'id': f?['id'] ?? uuid(),
      'index': previous?.events.length ?? 0,
      'previous': previous?.hash ?? '',
      'date': now(),
      'owner': owner,
      'title': f?['title'] ?? (title.trim().isEmpty ? fallback : title.trim()),
      'files': [...files, if (type == 'answer') ...answerArtifacts(text)]
          .map(
            (e) => {
              'bytes': e['bytes'],
              'digest': e['digest'],
              'name': e['name'],
            },
          )
          .toList(),
      'type': type,
      'text': text,
      'license': f?['license'] ?? license,
      'notice': f?['notice'] ?? notice,
      'provider': f?['provider'] ?? provider,
      'model': f?['model'] ?? model,
      'requestID': type == 'prompt' || type == 'copy'
          ? _markedRequest(request)
          : request,
      'responseID': response,
    };
    final payload = canonical(entry);
    final event = <String, dynamic>{
      'payload': payload,
      'signature': sign(_secret!, payload),
    };
    event['hash'] = hex(imprint(event));
    if (type == 'prompt' || type == 'copy')
      event['promptSignature'] = sign(_secret!, promptBody(entry, event, pub));
    final result = await keep(
      _sealed([...?previous?.events, event])..privateIndex = privateIndex,
    );
    onSigned?.call(result);
    return result;
  }
}

Future<Obj> fingerprintFile(String name) async {
  final file = File(name);
  demand(await FileSystemEntity.isFile(name), 'Choose a regular file.');
  final before = await file.stat();
  final hash = await sha256.bind(file.openRead()).first;
  final after = await file.stat();
  demand(
    before.size == after.size && before.modified == after.modified,
    'File changed. Retry.',
  );
  return {
    'name': path.basename(name),
    'digest': hash.toString(),
    'bytes': before.size,
  };
}

extension Receipt on Vault {
  Obj projectProof(Obj data) {
    demand(unlocked && data['format'] == 'origon-project-proof/1');
    final payload = jsonEncode(data);
    return {
      'payload': payload,
      'signature': sign(_secret!, 'Origon project proof v1\n$payload'),
    };
  }

  Obj receipt(Signed record) {
    demand(pub == record.pub && unlocked);
    final payload = canonical({
      'format': 'origon-receipt/1',
      'publicKey': pub,
      'id': record.id,
      'head': record.hash,
      'events': record.rows.length,
      'created': record.rows.last['date'],
      if (record.events.last['stamp'] != null)
        'stamp': record.events.last['stamp'],
    });
    return {'payload': payload, 'signature': sign(_secret!, payload)};
  }
}

Obj inspectReceipt(Obj raw, String cert) {
  demand(raw.length == 2);
  final Obj data = jsonDecode(raw['payload']);
  demand(
    data['format'] == 'origon-receipt/1' &&
        RegExp(r'^[0-9a-f]{64}$').hasMatch(data['head']),
  );
  verify(b64(data['publicKey']), raw['payload'], raw['signature']);
  if (data['stamp'] != null) {
    final String h = data['head'];
    data['verifiedTime'] = validateTimestamp(b64(data['stamp']), [
      for (int i = 0; i < 64; i += 2)
        int.parse(h.substring(i, i + 2), radix: 16),
    ], cert);
  }
  return data;
}
