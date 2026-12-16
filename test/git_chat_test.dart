import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:origon/brain.dart';
import 'package:origon/engine.dart';
import 'package:origon/file_marks.dart';
import 'package:origon/main.dart';
import 'package:origon/practice.dart';
import 'package:origon/provenance.dart';
import 'visual_test.dart' show fonts, readmePreviewSize;

void main() {
  testWidgets(
    'Sign a save and an agent commit, keep the report out of the chat, and honor a one-turn opt-out',
    (tester) async {
      tester.view.physicalSize = readmePreviewSize;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = Directory.systemTemp.createTempSync('origon-flow');
      addTearDown(() => dir.deleteSync(recursive: true));
      final root = Directory('${dir.path}/example')..createSync();
      final file = File('${root.path}/upload.ts')
        ..writeAsStringSync('# Example\n');
      final received = File('${dir.path}/input');
      final stub = File('${dir.path}/cli')
        ..writeAsStringSync(r'''#!/bin/sh
cat > ../input
if grep -q ORIGON_CHANGESET ../input; then
  cat > upload.ts <<'CODE'
export const upload = {
  timeout: 30_000,
  retries: 2,
  format: 'webp',
};
CODE
  mkdir -p docs tests
  printf '%s\n' '# Uploads' '' 'Each attempt times out after 30 seconds.' 'Failed uploads retry twice.' > docs/uploads.md
  printf '%s\n' "import { upload } from '../upload';" "expect(upload.retries).toBe(2);" > tests/upload.test.ts
  printf '%s\n' 'Uploads now time out after **30 seconds** and retry **twice**. I updated the guide and added a regression test.' 'ORIGON_CHANGESET {"files":["upload.ts","docs/uploads.md","tests/upload.test.ts"],"summary":"Retry slow uploads twice","checks":"Checked retry settings","passed":true}'
else
  echo "export const maxSize = 4096;" >> upload.ts
  echo "Left changes uncommitted."
fi
''');
      late Vault vault;
      await tester.runAsync(() async {
        await fonts();
        vault = Vault(
          File('${dir.path}/test.origon'),
          File('Resources/freetsa.pem').readAsStringSync(),
        );
        await vault.create('Test User', 'A test password');
        expect((await Process.run('chmod', ['700', stub.path])).exitCode, 0);
      });
      String git(List<String> args) {
        final result = Process.runSync(
          'git',
          args,
          workingDirectory: root.path,
        );
        expect(result.exitCode, 0, reason: result.stderr);
        return result.stdout.trim();
      }

      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(key: key, child: Origon(vault)));
      final dynamic state = tester.state(find.byType(Desk));
      await tester.runAsync(() async {
        await state.loadFolder(root.path);
        expect(Directory('${root.path}/.git').existsSync(), isTrue);
        git(['config', 'user.name', 'Test Runner']);
        git(['config', 'user.email', 'runner@example.invalid']);
        state.draft.editor.text =
            "export const upload = {\n  timeout: 5_000,\n  retries: 0,\n  format: 'webp',\n};\n";
        await WorkspaceUI(state).saveTab();
      });
      expect(tester.takeException(), isNull);
      expect(
        git(['log', '-1', '--format=%B']),
        contains(
          'Origon-Event: ${vault.entries.singleWhere((r) => !isVersion(r)).hash}',
        ),
      );
      final firstVersion = versionsFor(vault, state.directory).single;
      expect(firstVersion.info['trigger'], 'editor');
      expect(firstVersion.info['commit'], git(['rev-parse', 'HEAD']));
      expect(
        firstVersion.record.first['responseID'],
        vault.entries.singleWhere((r) => !isVersion(r)).hash,
      );
      expect(git(['show', 'HEAD:upload.ts']), file.readAsStringSync().trim());
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      state.resolved.clear();
      state.resolved['Codex'] = stub.path;
      state.agent = 'Codex';
      state.edit = true;
      state.nav('Workspace');
      await tester.pumpAndSettle();
      Future<void> shot(String name) async {
        if (Platform.environment.containsKey('ORIGON_PREVIEW')) {
          await expectLater(
            find.byKey(key),
            matchesGoldenFile('../build/$name.png'),
          );
        }
      }

      Future<void> send(String message, bool commit) async {
        final c = state.viewing == null ? state.taskBody : state.reply;
        c.text = message;
        await tester.pump();
        await tester.runAsync(() async {
          state.submit(existing: state.viewing);
          await Future<void>.delayed(const Duration(milliseconds: 60));
        });
        await tester.pumpAndSettle();
        expect(
          tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          commit,
        );
        if (commit) await shot('git-confirm');
        await tester.tap(find.text('Send'));
        await tester.pump();
        for (
          int i = 0;
          i < 500 && (state.sending || state.jobs.isNotEmpty);
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 24)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(state.jobs, isEmpty);
        expect(state.errors, isEmpty);
        final wire = received.readAsStringSync().trim();
        final current = vault.entries.singleWhere((r) => r.chat);
        expect(
          inspectPrompt(wire)['marker'],
          marker(current.events[current.events.length - 2]),
        );
        expect(messageBody(current.rows[current.rows.length - 2]), message);
        expect(wire.contains(reportPrefix), commit);
        expect(wire.split(ruleHeader).length, 2);
      }

      await send('Set a 30-second timeout for uploads and retry twice.', true);
      final chat = vault.entries.singleWhere((r) => r.chat);
      expect(
        git(['log', '-1', '--format=%B']),
        contains('Origon-Event: ${chat.events.first["hash"]}'),
      );
      final sha = git(['rev-parse', 'HEAD']);
      final edits = versionsFor(vault, state.directory);
      expect(edits.first.info['trigger'], 'agent');
      expect(edits.first.info['previous'], firstVersion.event);
      expect(edits.first.record.first['responseID'], chat.hash);
      expect(chat.rows.last['responseID'], 'Committed $sha');
      expect(chat.rows.last['text'], contains(reportPrefix));
      expect(messageBody(chat.rows.last), startsWith('Uploads now time out'));
      expect(find.text('3 files changed'), findsOneWidget);
      expect(find.textContaining(sha.substring(0, 8)), findsNothing);
      final paths = (chat.rows.last['files'] as List).map((f) => f['name']);
      expect(
        paths,
        containsAll([
          'workspace/upload.ts',
          'workspace/docs/uploads.md',
          'workspace/tests/upload.test.ts',
        ]),
      );
      final mark = readFileMark(file.resolveSymbolicLinksSync());
      expect(mark, artifactId(chat.hash, digest(file.readAsStringSync())));
      await shot('git-result');
      await tester.tap(find.text('View changes'));
      for (
        int i = 0;
        i < 100 &&
            find
                .textContaining('30_000', findRichText: true)
                .evaluate()
                .isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 24));
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('30_000', findRichText: true), findsWidgets);
      await shot('git-diff');
      expect(find.text('Before'), findsOneWidget);
      await tester.tap(find.text('Inline'));
      await tester.pumpAndSettle();
      expect(find.text('Before'), findsNothing);
      tester.view.physicalSize = const Size(750, 600);
      await tester.pumpAndSettle();
      await shot('git-inline');
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = readmePreviewSize;
      await tester.pumpAndSettle();
      await tester.tap(find.text('History'));
      for (
        int i = 0;
        i < 100 && find.text('Current changes').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 24));
      }
      await tester.pumpAndSettle();
      expect(find.text('Current changes'), findsOneWidget);
      await shot('git-history');
      await tester.tap(find.text('Current changes'));
      for (
        int i = 0;
        i < 100 && find.text('No pending changes').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 24));
      }
      await tester.pumpAndSettle();
      expect(find.text('No pending changes'), findsOneWidget);
      await tester.tap(find.byTooltip('Close changes'));
      await tester.pumpAndSettle();
      await send('Add another example, but do not commit.', false);
      expect(git(['rev-parse', 'HEAD']), sha);
      expect(git(['diff', '--name-only']), 'upload.ts');
      final last = vault.entries.singleWhere((r) => r.chat);
      expect(
        readFileMark(file.resolveSymbolicLinksSync()),
        artifactId(last.hash, digest(file.readAsStringSync())),
      );
      expect((last.rows.last['files'] as List).map((f) => f['name']), [
        'workspace/upload.ts',
        'response.txt',
      ]);
      await tester.pumpWidget(const SizedBox());
    },
    skip: Platform.isWindows,
  );
}
