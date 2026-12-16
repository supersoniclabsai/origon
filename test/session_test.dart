import 'dart:convert';
import 'dart:io';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:origon/main.dart';
import 'package:origon/engine.dart';
import 'package:origon/brain.dart';
import 'package:origon/notebook.dart';
import 'package:origon/desktop.dart';
import 'package:origon/file_marks.dart';
import 'visual_test.dart' show fonts;

void main() {
  final cert = File('Resources/freetsa.pem').readAsStringSync();
  test(
    'Setup drafts migrate into protected storage and reject modified ciphertext',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final v = Vault(File('${dir.path}/v'), cert);
      final b = Notebook(v);
      b.put('new', {'text': 'keep me'});
      expect(Notebook(v).get('new')['text'], 'keep me');
      await v.create('Test', 'temporary passphrase');
      b.adopt();
      expect(b.stagingKey.existsSync(), isFalse);
      expect(b.get('new')['text'], 'keep me');
      final f = b.root.listSync().whereType<File>().single;
      expect(latin1.decode(f.readAsBytesSync()), isNot(contains('keep me')));
      v.clear();
      expect(() => b.get('new'), throwsA(isA<Notice>()));
      await v.open('temporary passphrase');
      expect(b.get('new')['text'], 'keep me');
      final bytes = f.readAsBytesSync();
      bytes.last ^= 1;
      f.writeAsBytesSync(bytes);
      expect(() => b.get('new'), throwsA(isA<Notice>()));
      expect(() => b.put('new', {}), throwsA(isA<Notice>()));
      expect(f.existsSync(), isTrue);
    },
  );
  test('Relevant old messages survive bounded context', () {
    final list = [
      for (int i = 0; i < 64; i++)
        <String, dynamic>{
          'type': 'answer',
          'text':
              'Entry $i ${'x' * 450} ${i == 8 ? "calibration offset 18" : ""}',
        },
    ];
    final packed = compactHistory(
      list,
      budget: 4000,
      query: 'What calibration offset?',
    );
    expect(packed, contains('offset 18'));
    expect(packed.length, lessThanOrEqualTo(4000));
    expect(packed, contains('Entry 63'));
  });
  testWidgets(
    'Restores project drafts, replies, context, Markdown, zoom and memory scope after relaunch',
    (t) async {
      final tmp = Directory.systemTemp.createTempSync();
      addTearDown(() => tmp.deleteSync(recursive: true));
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1220, 810);
      addTearDown(t.view.reset);
      final dir = Directory('${tmp.path}/Helix')..createSync();
      final root = dir.resolveSymbolicLinksSync();
      final alt = Directory('${tmp.path}/Echo')..createSync();
      final file = File('${tmp.path}/test-vault');
      final request = jsonEncode({'scope': scope(root), 'project': 'Helix'});
      late Vault vault;
      late Signed a, b;
      await t.runAsync(() async {
        await fonts();
        vault = Vault(file, cert);
        await vault.create('Alex Reed', 'Test-only example password');
        final old = await vault.add(
          text: 'old value',
          license: 'Project memory',
          request: request,
        );
        await vault.add(
          title: 'Calibration',
          text: 'Calibrate at 94 dB.',
          license: 'Project memory',
          request: jsonEncode({
            'scope': scope(root),
            'supersedes': old.hash,
            'project': 'Helix',
          }),
        );
        final initial = await vault.add(
          title: 'Field recordings',
          text: 'How should we prepare the samples?',
          provider: 'Codex',
          type: 'prompt',
          request: request,
          model: 'Review',
        );
        a = await vault.add(
          previous: initial,
          type: 'answer',
          text:
              '## Sampling plan\n\nRecord **three samples** per station. Keep each clip at ${String.fromCharCode(96)}90s${String.fromCharCode(96)}.\n\n- Record the microphone gain.\n- Check the calibration before each session.\n\n' +
              '~~~python\nfor sample in samples:\n    normalize(sample, gain=94)\n~~~',
        );
        final next = await vault.add(
          title: 'Parser tests',
          text: 'Check the parser.',
          provider: 'Codex',
          type: 'prompt',
          request: request,
          model: 'Review',
        );
        b = await vault.add(previous: next, type: 'answer', text: 'Ready.');
      });
      var k = GlobalKey();
      Future<void> boot() async {
        k = GlobalKey();
        await t.pumpWidget(RepaintBoundary(key: k, child: Origon(vault)));
        await t.pumpAndSettle();
      }

      Future<void> capture(String name) async {
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        if (Platform.environment.containsKey('ORIGON_PREVIEW'))
          await expectLater(
            find.byKey(k),
            matchesGoldenFile('../build/$name.png'),
          );
      }

      await boot();
      dynamic state = t.state(find.byType(Desk));
      await t.runAsync(() async {
        await state.loadFolder(root);
      });
      state.nav('Workspace');
      await t.pumpAndSettle();
      state.taskBody.text = 'new project draft';
      expect(WorkspaceUI(state).pack('calibration', null), contains('94 dB'));
      expect(
        WorkspaceUI(state).pack('calibration', null),
        isNot(contains('old value')),
      );
      await t.runAsync(() async {
        await state.loadFolder(alt.path);
      });
      expect(state.taskBody.text, isEmpty);
      expect(
        WorkspaceUI(state).pack('calibration', null),
        isNot(contains('94 dB')),
      );
      state.taskBody.text = 'another project';
      await t.runAsync(() async {
        await state.loadFolder(root);
      });
      expect(state.taskBody.text, 'new project draft');
      state.nav('Record', record: b);
      state.reply.text = 'write a test';
      state.nav('Record', record: a);
      state.reply.text = 'Compare the evening samples.';
      await capture('rich');
      expect(find.byTooltip('Copy code'), findsOneWidget);
      if (!Platform.isWindows) {
        final messenger = t.binding.defaultBinaryMessenger;
        const code = 'for sample in samples:\n    normalize(sample, gain=94)';
        final id = artifactId(a.hash, digest(code));
        MethodCall? sent;
        messenger.setMockMethodCallHandler(desktop, (call) async {
          if (call.method == 'clipboardMark') return 'OGM1-$id';
          sent = call;
          return true;
        });
        await t.tap(find.byTooltip('Copy code'));
        await t.pumpAndSettle();
        expect(sent?.method, 'copyMarked');
        expect(sent?.arguments, [code, 'OGM1-$id']);
        expect(await clipboardMark(), id);
        messenger.setMockMethodCallHandler(desktop, null);
        await t.pump(const Duration(seconds: 5));
        await t.pumpAndSettle();
      }
      await t.tap(find.byTooltip('Add context and options'));
      await t.pumpAndSettle();
      await t.tap(find.text('Add from chat or memory'));
      await t.pumpAndSettle();
      await t.tap(find.text('Calibration').last);
      await capture('context');
      expect(WorkspaceUI(state).pack('check this', a), contains('94 dB'));
      WorkSession(state).resizeText(2);
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox());
      vault.clear();
      await t.runAsync(() async {
        vault = Vault(file, cert);
        await vault.open('Test-only example password');
      });
      await boot();
      state = t.state(find.byType(Desk));
      expect(state.zoom, 1.2);
      expect(state.viewing.id, a.id);
      expect(state.reply.text, 'Compare the evening samples.');
      expect(
        WorkSession(state).attachments(a.id)['Calibration'],
        'Calibrate at 94 dB.',
      );
      await t.tap(find.text('Calibration'));
      await t.pumpAndSettle();
      await t.tap(find.text('Move to chat'));
      await t.pumpAndSettle();
      await t.tap(find.text('Parser tests').last);
      await t.pumpAndSettle();
      expect(state.viewing.id, b.id);
      expect(state.reply.text, 'write a test');
      expect(WorkSession(state).attachments(a.id), isEmpty);
      expect(
        WorkSession(state).attachments(b.id)['Calibration'],
        'Calibrate at 94 dB.',
      );
      expect(vault.entries.firstWhere((e) => e.id == a.id).hash, a.hash);
      await t.sendKeyDownEvent(
        Platform.isMacOS
            ? LogicalKeyboardKey.metaLeft
            : LogicalKeyboardKey.controlLeft,
      );
      await t.sendKeyEvent(LogicalKeyboardKey.digit0);
      await t.sendKeyUpEvent(
        Platform.isMacOS
            ? LogicalKeyboardKey.metaLeft
            : LogicalKeyboardKey.controlLeft,
      );
      await t.pumpAndSettle();
      expect(state.zoom, 1);
      WorkSession(state).resizeText(5);
      t.view.physicalSize = const Size(820, 590);
      await capture('zoom');
      state.nav('Workspace');
      await capture('zoom-home');
      state.nav('Settings');
      await capture('zoom-settings');
      expect(state.taskBody.text, 'new project draft');
      state.lock();
      await t.pumpAndSettle();
      expect(state.reply.text, isEmpty);
      state.pass.text = 'Test-only example password';
      await t.runAsync(() async {
        await state.unlock();
      });
      await t.pumpAndSettle();
      expect(state.taskBody.text, 'new project draft');
      await t.pumpWidget(const SizedBox());
    },
  );
}
