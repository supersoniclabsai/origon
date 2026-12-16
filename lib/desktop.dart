import 'dart:ffi';
import 'dart:io';
import 'dart:convert';
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as path;
import 'package:flutter/services.dart';
import 'engine.dart';

const desktop = MethodChannel('origon/desktop');
List<String> winPaths(int mode, [String name = '']) {
  final pick = DynamicLibrary.executable()
      .lookupFunction<
        Int32 Function(Pointer<Utf16>, Int32, Pointer<Utf16>, Int32),
        int Function(Pointer<Utf16>, int, Pointer<Utf16>, int)
      >('origon_picker');
  final buffer = calloc<Uint16>(65536), input = name.toNativeUtf16();
  try {
    if (pick(buffer.cast(), 65535, input, mode) == 0) return [];
    final paths = <String>[];
    int i = 0;
    while (i < 65535 && buffer[i] != 0) {
      final p = (buffer + i).cast<Utf16>().toDartString();
      paths.add(p);
      i += p.length + 1;
      if (mode != 1) break;
    }
    return paths.length <= 1
        ? paths
        : paths.skip(1).map((e) => path.join(paths.first, e)).toList();
  } finally {
    calloc.free(buffer);
    malloc.free(input);
  }
}

Future<List<String>> pickFiles({bool multi = false}) async {
  if (Platform.isWindows) return winPaths(multi ? 1 : 0);
  return await desktop.invokeListMethod<String>('open', multi) ?? [];
}

Future<String?> folder() async => Platform.isWindows
    ? winPaths(2).firstOrNull
    : desktop.invokeMethod<String>('folder');
Future<bool> saveAs(String name, List<int> data, File vault) async {
  final dest = Platform.isWindows
      ? winPaths(0, name).firstOrNull
      : await desktop.invokeMethod<String>('save', name);
  if (dest == null) return false;
  demand(
    !path.equals(vault.absolute.path, path.absolute(dest)) &&
        (!await File(dest).exists() ||
            !await vault.exists() ||
            !await FileSystemEntity.identical(vault.path, dest)),
    'Choose a location outside the vault.',
  );
  await File(dest).writeAsBytes(data, flush: true);
  return true;
}

Future<String> textFile(String file) async {
  String s = '';
  if (file.toLowerCase().endsWith('.pdf')) {
    if (Platform.isMacOS) {
      s = await desktop.invokeMethod<String>('pdf', file) ?? '';
    } else {
      try {
        final result = await Process.run('pdftotext', [
          '-enc',
          'UTF-8',
          file,
          '-',
        ], stdoutEncoding: utf8);
        s = result.stdout;
      } on ProcessException {
        throw const Notice(
          'Install Poppler (pdftotext) or paste the text instead.',
        );
      }
    }
  } else {
    demand(await File(file).length() < 4000000, 'Choose a smaller text file.');
    s = await File(file).readAsString();
  }
  demand(
    s.trim().isNotEmpty && s.length < 4000000,
    'Use selectable text under four million characters.',
  );
  return s;
}

String pretty(String s) {
  final d = DateTime.tryParse(s)?.toLocal();
  if (d == null) return s;
  return '${['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1]} ${d.day}, ${d.year}   ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

String reportHtml(Signed r) {
  String escape(String s) => const HtmlEscape().convert(s);
  final body = StringBuffer();
  for (final (i, row) in r.rows.indexed) {
    body.write(
      '<section><h3>${escape(row['type'])} · ${escape(row['date'])}</h3><pre>${escape(row['text'])}</pre>',
    );
    for (final f in row['files']) {
      body.write(
        '<p>${escape(f['name'])} · ${f['bytes']} bytes<br><code>${escape(f['digest'])}</code></p>',
      );
    }
    body.write(
      '<p>${escape(row['provider'])} ${escape(row['model'])} ${escape(row['requestID'])} ${escape(row['responseID'])}</p>',
    );
    final e = r.events[i];
    if (e['promptSignature'] != null)
      body.write('<p>Fingerprint · ${marker(e)}</p>');
    if (r.dates[e['hash']] != null)
      body.write('<p>FreeTSA · ${r.dates[e['hash']]}</p>');
    body.write('<code>SHA-256 · ${e['hash']}</code></section>');
  }
  return '''<!doctype html><html lang="en"><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'"><title>Origon — ${escape(r.title)}</title><style>body{margin:4em auto;max-width:780px;padding:0 22px;font:16px/1.6 system-ui;color:#192038;overflow-wrap:anywhere}section{border-top:1px solid #ddd;margin-top:24px}h3{color:#443ec8}pre{font:inherit;white-space:pre-wrap}code{font:12px monospace}</style><body><h3>Origon · Signed record</h3><h1>${escape(r.title)}</h1><p>${escape(r.first['owner'])} · ${escape(r.id)}</p><code>Ed25519 · ${r.pub}</code><pre>${escape(r.first['notice'])}</pre>$body<hr><p>Reading copy. Verify the signed JSON and compare the public key separately. Local signatures cannot prove legal identity or provider acceptance.</p></body></html>''';
}

Future<bool> writeMarkedClipboard(String text, String locator) async {
  if (text.contains('\x00')) return false;
  final mark = 'OGM1-$locator';
  if (Platform.isWindows) {
    final write = DynamicLibrary.executable()
        .lookupFunction<
          Int32 Function(Pointer<Utf16>, Pointer<Utf16>),
          int Function(Pointer<Utf16>, Pointer<Utf16>)
        >('origon_copy');
    return using(
      (arena) =>
          write(
            text.toNativeUtf16(allocator: arena),
            mark.toNativeUtf16(allocator: arena),
          ) ==
          1,
    );
  }
  try {
    return await desktop.invokeMethod<bool>('copyMarked', [text, mark]) ??
        false;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
}

Future<String?> clipboardMark() async {
  String? mark;
  if (Platform.isWindows) {
    final read = DynamicLibrary.executable()
        .lookupFunction<
          Int32 Function(Pointer<Utf16>),
          int Function(Pointer<Utf16>)
        >('origon_clipboard_mark');
    mark = using((arena) {
      final buffer = arena<Uint16>(30).cast<Utf16>();
      return read(buffer) == 1 ? buffer.toDartString(length: 29) : null;
    });
  } else {
    try {
      mark = await desktop.invokeMethod<String>('clipboardMark');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
  return RegExp(r'^OGM1-([0-9a-f]{24})$').firstMatch(mark ?? '')?[1];
}
