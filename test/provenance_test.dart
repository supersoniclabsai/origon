import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:origon/engine.dart';
import 'package:origon/provenance.dart';
import 'package:origon/visual_match.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final cert = File('Resources/freetsa.pem').readAsStringSync();
  test(
    'Private project history, selective disclosure, independent verifier and tamper resistance',
    () async {
      final d = Directory.systemTemp.createTempSync();
      addTearDown(() => d.deleteSync(recursive: true));
      final root = Directory('${d.path}/Aster')..createSync();
      final dir = root.resolveSymbolicLinksSync();
      final v = Vault(File('${d.path}/sample'), cert);
      await v.create('Aster Studio', 'A synthetic password');
      final stampQueue = <String>[];
      v.onSigned = (r) => stampQueue.add(r.hash);
      File put(String name, String data) => File('$dir/$name')
        ..createSync(recursive: true)
        ..writeAsStringSync(data);
      final log = ProjectLog(v);
      await expectLater(log.capture(dir), throwsA(isA<Notice>()));
      put('.env', 'hidden');
      put('secrets.txt', 'hidden');
      put('build/f.docx', 'output');
      put('secret/key.md', 'hidden');
      put('docs/notes.md', 'do not share this');
      put('lib/beat.dart', 'int beat(int ms) => 60000 ~/ ms;\n');
      final f = put('README.md', '# Aster\n');
      put('notes.pdf', 'binary test');
      put('folder/z.md', 'private');
      put('export.origon.json', 'old certificate');
      if (!Platform.isWindows) Link('$dir/symlink.md').createSync(f.path);
      final initial = (await log.capture(dir))!;
      expect(initial.files.map((x) => x['name']), [
        'README.md',
        'docs/notes.md',
        'folder/z.md',
        'lib/beat.dart',
        'notes.pdf',
      ]);
      expect(await log.capture(dir), isNull);
      f.writeAsStringSync('# Aster\nFind a song from a tapped rhythm.\n');
      const decision =
          'I chose relative intervals so a slower tempo still matches.';
      final pair = await Future.wait([
        log.capture(dir, decision: decision),
        log.capture(dir),
      ]);
      expect(pair.last, isNull);
      final second = pair.first!;
      expect(stampQueue, [initial.event, second.event]);
      expect(FileDelta(initial.files, second.files).modified, ['README.md']);
      expect(second.info['previous'], initial.event);
      expect(second.files[1]['salt'], initial.files[1]['salt']);
      expect(second.files[0]['salt'], isNot(initial.files[0]['salt']));
      final pub = v.pub;
      v.clear();
      await v.open('A synthetic password');
      final latest = versionsFor(v, dir).first;
      latest.validateIndex();
      expect(latest.statement!['text'], decision);
      expect(versionsFor(v, d.path), isEmpty);
      final file = File('${d.path}/share.json');
      Future<int> independent(List<String> args) async {
        final r = await Process.run('node', ['verify.mjs', file.path, ...args]);
        return r.exitCode;
      }

      Obj check(Disclosure mode, {int index = 0, bool include = false}) {
        final wrapper = exportProject(
          v,
          latest,
          mode,
          index: index,
          includeNote: include,
        );
        file.writeAsStringSync(jsonEncode(wrapper));
        final proof = ProjectProof(wrapper, cert, expectedKey: pub);
        expect(proof.history.length, 2);
        expect(proof.mode, mode);
        expect(proof.note, include ? decision : null);
        return wrapper;
      }

      final wrapper = check(Disclosure.summary);
      expect(jsonEncode(wrapper), isNot(contains('README.md')));
      expect(await independent([]), 0);
      expect(await independent([pub, '--file', f.path]), isNonZero);
      expect(
        () => ProjectProof(wrapper, cert, expectedKey: 'different'),
        throwsA(isA<Notice>()),
      );
      expect(
        () => ProjectProof({
          ...wrapper,
          'signature': initial.record.raw['seal'],
        }, cert),
        throwsA(isA<Notice>()),
      );
      final all = check(Disclosure.all, include: true);
      expect(await independent([pub, '--file', f.path]), 0);
      for (int i = 0; i < latest.count; i++) {
        final one = check(Disclosure.file, index: i);
        expect(ProjectProof(one, cert).files.single, latest.files[i]);
        expect(await independent([]), 0);
      }
      final selective = check(Disclosure.file);
      final out = jsonEncode(selective);
      for (final hidden in [
        'lib/beat.dart',
        'do not share this',
        'docs/notes.md',
        decision,
        'relative intervals',
        dir,
        'Find a song',
        latest.files[1]['digest'],
      ]) {
        expect(out, isNot(contains(hidden)));
      }
      expect(await independent(['--file', f.path]), 0);
      expect(
        await independent([pub, '--file', '$dir/docs/notes.md']),
        isNonZero,
      );
      expect(await independent([initial.event]), isNonZero);
      final renamed = File('${d.path}/copy.txt')
        ..writeAsStringSync(f.readAsStringSync());
      expect((await findFingerprint(renamed.path, latest.files)).exact, isTrue);
      expect(await independent([pub, '--file', renamed.path]), 0);
      renamed.writeAsStringSync('changed');
      expect(await independent([pub, '--file', renamed.path]), isNonZero);
      if (Platform.environment.containsKey('ORIGON_PREVIEW')) {
        File('build/Aster.origon.json').writeAsStringSync(out);
        f.copySync('build/Aster.md');
        File('build/Aster-key.txt').writeAsStringSync(pub);
      }
      Future<void> reject(Obj packed, void Function(dynamic) change) async {
        final data = jsonDecode(packed['payload']);
        change(data);
        final forged = v.projectProof(data);
        expect(() => ProjectProof(forged, cert), throwsA(anything));
        file.writeAsStringSync(jsonEncode(forged));
        expect(await independent([]), isNonZero);
      }

      await reject(selective, (j) => j['versions'].removeAt(0));
      await reject(selective, (j) => j['versions'][1] = j['versions'][0]);
      await reject(selective, (j) => j['file']['name'] = 'bad.md');
      await reject(selective, (j) => j['path'][0] = initial.root);
      await reject(selective, (j) => j['index'] = 4);
      await reject(all, (j) => j['files'].removeLast());
      await reject(all, (j) => j['note']['text'] = 'A fabricated statement');
      await reject(
        all,
        (j) => j['versions'][1]['events'][0]['stamp'] = jsonDecode(
          File('test/time.json').readAsStringSync(),
        )['events'][0]['stamp'],
      );
      final canceled = log.capture(dir, decision: 'too late');
      v.clear();
      await expectLater(canceled, throwsA(isA<Notice>()));
    },
  );

  test('Visual near matches never establish exact inclusion', () async {
    final d = Directory.systemTemp.createTempSync();
    addTearDown(() => d.deleteSync(recursive: true));
    Future<File> art(String name, int size, int seed) async {
      final f = File('${d.resolveSymbolicLinksSync()}/$name.png');
      final recorder = ui.PictureRecorder();
      final c = ui.Canvas(recorder);
      c.scale(size / 144);
      for (int y = 0; y < 9; y++) {
        for (int x = 0; x < 9; x++) {
          final n = (x * 117 + y * y * 73 + seed * (x + 2) * y * 37) % 256;
          c.drawRect(
            ui.Rect.fromLTWH(x * 16, y * 16, 16, 16),
            ui.Paint()..color = ui.Color.fromARGB(255, n, n, n),
          );
        }
      }
      final picture = recorder.endRecording();
      final im = await picture.toImage(size, size);
      final data = await im.toByteData(format: ui.ImageByteFormat.png);
      f.writeAsBytesSync(data!.buffer.asUint8List());
      im.dispose();
      picture.dispose();
      return f;
    }

    final original = await art('a', 576, 3);
    final copy = await art('b', 288, 3);
    final diff = await art('c', 288, 6);
    final fp = await fingerprintFile(original.path);
    fp['visual'] = await visualPrint(original.path, fp);
    expect(fp['visual'], isNotNull);
    final result = await findFingerprint(copy.path, [fp]);
    expect(result.exact, false);
    expect(result.match, fp);
    if (Platform.isMacOS) {
      final jpg = '${d.resolveSymbolicLinksSync()}/compressed.jpg';
      final convert = await Process.run('/usr/bin/sips', [
        '-s',
        'format',
        'jpeg',
        '-s',
        'formatOptions',
        '75',
        original.path,
        '--out',
        jpg,
      ]);
      expect(convert.exitCode, 0);
      final similar = await findFingerprint(jpg, [fp]);
      expect(similar.exact, false);
      expect(similar.match, fp);
    }
    expect((await findFingerprint(diff.path, [fp])).match, isNull);
  });
}
