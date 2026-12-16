// ignore_for_file: deprecated_member_use
import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:origon/engine.dart';
import 'package:origon/main.dart';
import 'package:origon/brain.dart';
import 'trace_test.dart' show original, sample;

const readmePreviewSize = Size(1200, 810);

Future<void> fonts() async {
  final material = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await material.load();
  for (final name in ['Keyline', 'Lilex', 'Allo']) {
    final loader = FontLoader(name);
    for (final f in Directory(
      'Resources/fonts',
    ).listSync().where((e) => e.path.contains(name))) {
      loader.addFont(rootBundle.load(f.path));
    }
    await loader.load();
  }
}

void main() {
  testWidgets('Project, code, map and signed chat layouts', (tester) async {
    await tester.runAsync(fonts);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1220, 810);
    addTearDown(tester.view.reset);
    final tmp = Directory.systemTemp.createTempSync();
    addTearDown(() => tmp.deleteSync(recursive: true));
    final root = Directory('${tmp.path}/Helix')..createSync();
    final dir = root.resolveSymbolicLinksSync();
    for (final entry in {
      'README.md':
          '# Helix\n\nLocal analysis of sound events in urban parks.\n\n## Research\n\n- [[Sampling plan]]\n- [[Field notes]]\n- [[Calibration]]\n- [Parser](src/parser.py)\n\n## Milestones\n\n- [x] Import field recordings\n- [ ] Compare daytime and evening samples',
      'research/Field notes.md':
          '# Field notes\n\nNoise events under the old pier on Sunday evening.\n\n[[Calibration]]',
      'research/Sampling plan.md':
          '# Sampling plan\n\nThree 90-second recordings at every station.',
      'research/Calibration.md':
          '# Calibration\n\nCompare each microphone against the same signal.',
      'src/parser.py':
          'from pathlib import Path\n\ndef get_samples(root):\n    return sorted(Path(root).glob("*.wav"))\n',
      'src/filters.py': 'def low_pass(values):\n    return min(values)',
      'setup.yaml': 'version: 1',
      'tests/test_parser.py': 'def test_parser():\n    assert True',
    }.entries) {
      writeDoc(dir, entry.key, entry.value);
    }
    late Vault vault;
    await tester.runAsync(() async {
      vault = Vault(
        File('${tmp.path}/sample.origon'),
        File('Resources/freetsa.pem').readAsStringSync(),
      );
    });
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: Origon(vault)));
    Future<void> shot(String name) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: name);
      if (Platform.environment.containsKey('ORIGON_PREVIEW'))
        await expectLater(
          find.byKey(key),
          matchesGoldenFile('../build/$name.png'),
        );
    }

    await shot('home');
    final dynamic state = tester.state(find.byType(Desk));
    await tester.runAsync(() async {
      await state.loadFolder(dir);
    });
    await tester.runAsync(() async {
      await vault.create('Alex Reed', 'A secure test password');
      final r = await vault.add(
        text: 'Summarize the sampling plan and propose the next step.',
        title: 'Sampling protocol',
        type: 'prompt',
        provider: 'Codex',
        model: 'Review',
        request: jsonEncode({
          'scope': scope(dir),
          'project': 'Helix',
          'packed': true,
        }),
      );
      await vault.add(
        text:
            'The plan calls for three 90-second recordings at each station. Record the microphone gain with every sample so the comparison stays reproducible.',
        previous: r,
        type: 'answer',
      );
      await vault.add(
        text: 'Keep raw recordings on the lab machine.',
        title: 'Data handling',
        license: 'Project memory',
        request: jsonEncode({'scope': scope(dir), 'project': 'Helix'}),
      );
      state.dockId = r.id;
    });
    state.redraw();
    await shot('conversation');
    state.dockId = null;
    state.redraw();
    await shot('editor');
    tester.view.physicalSize = const Size(820, 590);
    await shot('small-editor');
    tester.view.physicalSize = const Size(1220, 810);
    await tester.pump();
    await tester.tap(find.text('parser.py').first);
    await shot('code');
    Future<void> tap(Finder item) async {
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    Future<void> project(String name) async {
      await tap(find.byTooltip('Project menu'));
      expect(find.text('Editor'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(PopupMenuItem<String>),
          matching: find.text('Project brain'),
        ),
        findsOneWidget,
      );
      await tap(find.text(name).last);
    }

    await tap(find.text('Sampling protocol').first);
    await tap(find.byTooltip('Full conversation'));
    await shot('chat');
    expect(find.text('Signed'), findsOneWidget);
    expect(find.text('Export'), findsNothing);
    expect(find.text('Signature details'), findsNothing);
    expect(find.textContaining('OG1-'), findsNothing);
    expect(find.text('New chat'), findsOneWidget);
    expect(find.text('Editor'), findsNothing);
    await tap(find.text('Signed'));
    await shot('signature');
    expect(find.text('Signed receipt'), findsOneWidget);
    await tap(find.byTooltip('Close'));
    await tester.enterText(find.byType(TextField), 'My next question');
    await tap(find.text('New chat'));
    await tester.enterText(find.byType(TextField), 'A different draft');
    await tap(find.text('Sampling protocol').first);
    expect(find.text('My next question'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    tester.view.physicalSize = const Size(820, 590);
    await shot('small-chat');
    tester.view.physicalSize = const Size(1220, 810);
    await tester.pump();
    await project('Project brain');
    await shot('brain');
    tester.view.physicalSize = const Size(820, 590);
    await shot('small-map');
    tester.view.physicalSize = const Size(1220, 810);
    await tester.pump();
    await tap(find.text('Tasks').first);
    await shot('tasks');
    await project('Memory');
    await shot('memory');
    await tap(find.text('New chat'));
    expect(find.text('A different draft'), findsOneWidget);
    await shot('compose');
    state.agent = 'OpenAI API';
    state.redraw();
    await tester.pump();
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'First line');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(state.taskBody.text, 'First line\n');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('API key'), findsOneWidget);
    await tap(find.text('Cancel'));
    expect(state.taskBody.text, 'First line\n');
    await tap(find.text('Tools'));
    await tap(find.text('Vault').last);
    await shot('vault');
    await tap(find.text('Tools'));
    await tap(find.text('Sign work').last);
    await shot('sign');
    await tap(find.text('Tools'));
    await tap(find.text('Monitor').last);
    await tap(find.text('Compare'));
    await tester.runAsync(() async {
      final q = await vault.add(
        type: 'prompt',
        provider: 'Codex',
        model: 'Review',
        title: 'Detect gaps in a rhythm track',
        text: 'How can we compare intervals between beats?',
      );
      await vault.add(
        previous: q,
        type: 'answer',
        text: 'Here is a scoring function.\n```dart\n$original\n```',
      );
    });
    state.source.text = sample;
    await tester.runAsync(() async {
      await state.compare();
    });
    await shot('trace');
    expect(find.text('Similar code'), findsOneWidget);
    await tap(find.text('View original'));
    expect(
      find.text('How can we compare intervals between beats?'),
      findsOneWidget,
    );
    await tap(find.text('Done'));
    state.nav('Settings');
    await shot('privacy');
    await tap(find.text('Ollama only'));
    expect(state.ollamaOnly, true);
    expect(state.agent, 'Ollama');
    await tap(find.text('Repeat marks in prose'));
    expect(state.promptMarks, true);

    await tester.pumpWidget(const SizedBox());
  });
}
