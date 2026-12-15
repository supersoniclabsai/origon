import 'dart:io';
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:origon/brain.dart';
import 'package:origon/engine.dart';
import 'package:origon/main.dart';
import 'visual_test.dart' show fonts;

void main() {
  testWidgets(
    'Local starters create editable drafts. Guide search, navigation and keyboard help preserve input.',
    (t) async {
      t.view.physicalSize = const Size(1220, 810);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final dir = Directory.systemTemp.createTempSync('origon-start');
      addTearDown(() => dir.deleteSync(recursive: true));
      final alpha = (Directory(
        '${dir.path}/Rhythm',
      )..createSync()).resolveSymbolicLinksSync();
      final beta = (Directory(
        '${dir.path}/Lab',
      )..createSync()).resolveSymbolicLinksSync();
      writeDoc(
        alpha,
        'README.md',
        '# Rhythm\n\nA music search tool.\n- [ ] Adjust tempo matching\n- [x] Record taps',
      );
      writeDoc(beta, 'notes.md', '# Lab\nMeasure microphone gain.');
      late Vault vault;
      await t.runAsync(() async {
        await fonts();
        vault = Vault(
          File('${dir.path}/test.origon'),
          File('Resources/freetsa.pem').readAsStringSync(),
        );
        await vault.create('Demo', 'Secret phrase.');
        final r = await vault.add(
          text: 'Find a song from a tapped rhythm.',
          title: 'Rhythm search',
          type: 'prompt',
          request: jsonEncode({'scope': scope(alpha)}),
          provider: 'Codex',
          model: 'Review',
        );
        await vault.add(
          text: 'Match intervals between taps.',
          type: 'answer',
          previous: r,
        );
        await vault.add(
          text: 'Compare signals at 94 dB.',
          license: 'Project memory',
          title: 'Gain',
          request: jsonEncode({'scope': scope(beta)}),
        );
      });
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(key: key, child: Origon(vault)));
      final dynamic desk = t.state(find.byType(Desk));
      Future<void> shot(String name) async {
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        if (Platform.environment.containsKey('ORIGON_PREVIEW')) {
          await expectLater(
            find.byKey(key),
            matchesGoldenFile('../build/$name.png'),
          );
        }
      }

      Future<void> ready() async {
        for (
          int i = 0;
          i < 30 && find.text('Origon guide').evaluate().isEmpty;
          i++
        ) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await t.pump(const Duration(milliseconds: 30));
        }
        await t.pumpAndSettle();
        expect(find.text('Origon guide'), findsOneWidget);
      }

      Future<void> project(String root) async {
        await t.runAsync(() async {
          await desk.loadFolder(root);
        });
        desk.nav('Workspace');
        await t.pumpAndSettle();
      }

      await t.pumpAndSettle();
      await t.tap(find.text('Plan a build'));
      await t.pumpAndSettle();
      expect(desk.taskBody.text, contains('prototype'));
      expect(desk.jobs, isEmpty);
      expect(vault.entries, hasLength(2));
      final saved = desk.taskBody.text;
      await t.tap(find.text('Guide'));
      await ready();
      await shot('guide');
      await t.enterText(find.byType(EditableText).last, 'receipt');
      await t.pumpAndSettle();
      expect(find.text('Export a receipt'), findsWidgets);
      await shot('guide-search');
      await t.enterText(find.byType(EditableText).last, 'xyzzzz');
      await t.pumpAndSettle();
      expect(find.text('No matching topics'), findsOneWidget);
      await t.tap(find.byTooltip('Clear search'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Close guide'));
      await t.pumpAndSettle();
      expect(desk.taskBody.text, saved);
      desk.taskBody.clear();
      await project(alpha);
      await shot('starters');
      await t.tap(find.text('Prioritize tasks'));
      await t.pumpAndSettle();
      expect(desk.refs['Open tasks'], contains('Adjust tempo'));
      expect(desk.refs['Open tasks'], isNot(contains('Record taps')));
      expect(desk.taskBody.text, contains('open task'));
      expect(desk.jobs, isEmpty);
      final draft = desk.taskBody.text;
      await project(beta);
      expect(find.text('Continue last chat'), findsNothing);
      expect(find.text('Review decisions'), findsOneWidget);
      expect(desk.refs, isEmpty);
      desk.useMemory = false;
      desk.redraw();
      await t.pumpAndSettle();
      expect(find.text('Review decisions'), findsNothing);
      await project(alpha);
      expect(desk.taskBody.text, draft);
      desk.taskBody.clear();
      await t.pumpAndSettle();
      expect(find.text('Summarize'), findsOneWidget);
      ContextUI(desk).addExcerpt(null, 'Notes', 'More details');
      await t.pumpAndSettle();
      await t.tap(find.text('Compare sources'));
      await t.pumpAndSettle();
      expect(desk.taskBody.text, contains('Compare the attached sources'));
      expect(desk.jobs, isEmpty);
      t.view.physicalSize = const Size(756, 570);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.f1);
      await ready();
      await shot('guide-compact');
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.text('Origon guide'), findsNothing);
      expect(desk.taskBody.text, contains('Compare the attached sources'));
      desk.nav('Memory');
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.f1);
      await ready();
      expect(find.text('Use project memory'), findsWidgets);
      await t.pumpWidget(const SizedBox());
    },
  );
}
