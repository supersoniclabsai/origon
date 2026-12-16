import 'dart:ffi';
import 'dart:isolate';
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as path;
import 'brain.dart';
import 'engine.dart';
import 'provenance.dart';

const workspacePrefix = 'workspace/';
final _mark = lib
    .lookupFunction<
      Int32 Function(Pointer<Utf8>, Ptr, Ptr),
      int Function(Pointer<Utf8>, Ptr, Ptr)
    >('origon_mark');

String artifactId(String event, String hash) =>
    digest('origon/artifact/1\n$event\n$hash').substring(0, 24);

String? readFileMark(String file) => using((arena) {
  final out = arena<Uint8>(29);
  if (_mark(path.absolute(file).toNativeUtf8(allocator: arena), nullptr, out) !=
      1)
    return null;
  final mark = String.fromCharCodes(out.asTypedList(29));
  return RegExp(r'^OGM1-[a-f0-9]{24}$').hasMatch(mark)
      ? mark.substring(5)
      : null;
});

bool _attach(String file, String event, String hash) => using((arena) {
  final expected = arena<Uint8>(32);
  for (var i = 0; i < 32; i++) {
    expected[i] = int.parse(hash.substring(2 * i, 2 * i + 2), radix: 16);
  }
  final label = 'OGM1-${artifactId(event, hash)}'.toNativeUtf8(
    allocator: arena,
  );
  return _mark(file.toNativeUtf8(allocator: arena), expected, label.cast()) ==
      1;
});

typedef FileBaseline = Map<String, String>;

Future<FileBaseline> beforeAgent(String root) async => {
  for (final f in await scanProject(root, sourceOnly: true))
    f['name']: f['digest'],
};

Future<List<Obj>> observedFiles(String root, FileBaseline baseline) async => [
  for (final f in await scanProject(root, sourceOnly: true))
    if (baseline[f['name']] != f['digest'])
      {...f, 'name': '$workspacePrefix${f['name']}'},
];

Future<int> attachFileMarks(String root, Signed record) {
  final hash = record.hash;
  final files = (record.rows.last['files'] as List).cast<Obj>();
  return _attachAll(root, hash, files);
}

Future<int> _attachAll(
  String root,
  String event,
  List<Obj> files,
) => Isolate.run(() {
  var applied = 0;
  for (final f in files) {
    final name = f['name'] as String;
    if (!name.startsWith(workspacePrefix)) continue;
    final relative = name.substring(workspacePrefix.length);
    try {
      final file = safeFile(root, relative);
      if (_attach(file.path, event, f['digest'])) applied++;
    } on Exception {
      // The signed digest remains available on read-only or unsupported volumes.
      continue;
    }
  }
  return applied;
});
