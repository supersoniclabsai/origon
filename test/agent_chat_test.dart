import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:origon/engine.dart';
import 'package:origon/main.dart';
import 'visual_test.dart' show fonts;

void main() {
  testWidgets(
    'Send and sign two turns with consent scoped to one review chat',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('origon-dialog');
      addTearDown(() => dir.deleteSync(recursive: true));
      final folder = Directory('${dir.path}/workspace')..createSync();
      final received = File('${folder.path}/received.txt');
      final stub = File('${dir.path}/local-test');
      stub.writeAsStringSync(
        '#!/bin/sh\ncat > received.txt\nprintf "Local test response"\n',
      );
      late Vault vault;
      await tester.runAsync(() async {
        vault = Vault(
          File('${dir.path}/test.origon'),
          File('Resources/freetsa.pem').readAsStringSync(),
        );
        await fonts();
        await vault.create('Test', 'A test password');
        expect((await Process.run('chmod', ['700', stub.path])).exitCode, 0);
      });
      await tester.pumpWidget(Origon(vault));
      final dynamic state = tester.state(find.byType(Desk));
      await tester.runAsync(() async {
        await state.loadFolder(folder.path);
      });
      state.resolved.clear();
      state.resolved['Codex'] = stub.path;
      state.agent = 'Codex';
      state.nav('Workspace');
      await tester.pumpAndSettle();
      Future<void> send(String text, {required bool confirm}) async {
        await tester.enterText(find.byType(TextField), text);
        await tester.pump();
        late Future<void> pending;
        await tester.runAsync(() async {
          pending = state.submit(existing: state.viewing);
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 340));
        expect(
          find.text('Send to Codex?'),
          confirm ? findsOneWidget : findsNothing,
        );
        if (confirm) {
          final check = find.byType(CheckboxListTile);
          await tester.ensureVisible(check);
          await tester.pumpAndSettle();
          await tester.tap(check);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Send'));
          await tester.pump();
        }
        for (
          int i = 0;
          i < 200 && (state.sending || state.jobs.isNotEmpty);
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(state.sending, isFalse);
        expect(state.jobs, isEmpty);
        await tester.runAsync(
          () => pending.timeout(const Duration(seconds: 1)),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(state.errors, isEmpty);
        expect(find.text('Signed'), findsOneWidget);
        final r = vault.entries.single;
        expect(r.rows.last['text'], 'Local test response');
        expect(
          inspectPrompt(received.readAsStringSync().trim())['marker'],
          marker(r.events[r.events.length - 2]),
        );
      }

      await send('First message', confirm: true);
      expect(state.approved.length, 1);
      await send('Second message', confirm: false);
      expect(vault.entries.single.rows.length, 4);
      expect(
        (await tester.runAsync(
          () => Process.run('git', [
            'branch',
            '--list',
          ], workingDirectory: folder.path),
        ))!.stdout,
        isEmpty,
      );
      expect(state.reply.text, '');
      expect(find.text('Local test response'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Chat options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chat context'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(state.approved, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
    skip: Platform.isWindows,
  );
}
