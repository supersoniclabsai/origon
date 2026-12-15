// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'visual_test.dart' show fonts;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:origon/main.dart';
import 'package:origon/agents.dart';
import 'package:origon/brain.dart';
import 'package:origon/engine.dart';
import 'package:origon/monitor.dart';
import 'package:origon/studio.dart';

void main() {
  final cert = File('Resources/freetsa.pem').readAsStringSync();
  test('Index, navigation, updates and safe saves', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final root = dir.resolveSymbolicLinksSync();
    writeDoc(
      root,
      'README.md',
      '# Aster\n\nRead [[notes/Engine|engine]] and [source](lib/app.dart).',
    );
    final first = writeDoc(
      root,
      'notes/Engine.md',
      '---\ntitle: "Index design"\n---\n\nSearch the registry.',
    );
    writeDoc(root, 'lib/app.dart', "import 'core.dart';\nvoid main(){}");
    writeDoc(root, 'lib/core.dart', '// ok');
    File('$root/.env').writeAsStringSync('KEY=hidden');
    File('$root/tokens.json').writeAsStringSync('secret');
    if (!Platform.isWindows)
      Link('$root/link.md').createSync('$root/README.md');
    final index = Index()..update(await indexProject(root, {}));
    expect(index.docs, hasLength(4));
    expect(
      index.edges['README.md'],
      containsAll(['notes/Engine.md', 'lib/app.dart']),
    );
    expect(index.back['lib/core.dart'], contains('lib/app.dart'));
    expect(index.find('registry').single.title, 'Index design');
    expect(index.markdown('Aster'), contains('Index design'));
    expect(() => writeDoc(root, '../outside.md', 'no'), throwsA(isA<Notice>()));
    writeDoc(root, first.path, 'updated document', before: first);
    expect(
      () => writeDoc(root, first.path, 'overwrite', before: first),
      throwsA(isA<Notice>()),
    );
    expect(
      (await indexProject(root, {
        for (final d in index.docs.values) d.path: d.version,
      })).updated.keys,
      [first.path],
    );
  });
  test('Compact history keeps recent detail and tree covers every event', () {
    final rows = List.generate(
      64,
      (i) => <String, dynamic>{
        'type': i.isEven ? 'prompt' : 'answer',
        'text': 'Message $i ${'X' * 1800}.',
      },
    );
    final raw = rows.fold<int>(
      0,
      (s, row) => s + (row['text'] as String).length,
    );
    final brief = compactHistory(rows);
    expect(brief.length, lessThanOrEqualTo(12000));
    expect(brief, contains('Message 63'));
    expect(brief, contains('Message 62'));
    final roots = MemoryNode.view(rows.map<String>((r) => r['text']).toList());
    expect(roots.first.start, 0);
    expect(roots.last.end, 63);
    expect(roots.fold<int>(0, (n, e) => n + e.end - e.start + 1), rows.length);
    print(
      'Synthetic history · $raw original characters · ${brief.length} sent',
    );
  });
  test(
    'Concurrent saves, minimized receipt, tamper check, CLI input and source match',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final vault = Vault(File('${dir.path}/test.origon'), cert);
      await vault.create('Team', 'Good password!');
      await Future.wait(List.generate(8, (i) => vault.add(text: 'doc $i')));
      final r = await vault.add(
        text: 'The most unusual test sentence has eight words.',
        type: 'prompt',
        provider: 'Codex',
        request: '{"packed":true}',
      );
      final back = await vault.add(
        text: 'Answer from CLI',
        previous: r,
        type: 'answer',
      );
      final next = await vault.add(
        text: 'second request',
        previous: back,
        type: 'prompt',
        request: '{"packed":true}',
      );
      expect(messages(next), hasLength(1));
      expect(asContext(next), isNot(contains('unusual')));
      final raw = vault.receipt(next);
      expect(jsonEncode(raw), isNot(contains('unusual')));
      expect(inspectReceipt(raw, cert)['head'], next.hash);
      raw['payload'] = raw['payload'].toString().replaceAll(
        next.hash,
        '0' * 64,
      );
      expect(() => inspectReceipt(raw, cert), throwsA(isA<Notice>()));
      if (!Platform.isWindows) {
        final exe = File('${dir.path}/stub');
        exe.writeAsStringSync('#!/bin/sh\ncat\n');
        await Process.run('chmod', ['700', exe.path]);
        expect(
          inspectPrompt(
            await localRun(
              exe.path,
              asContext(next),
              Job('Codex', dir.path, false),
            ),
          )['marker'],
          marker(next.events.last),
        );
      }
      final results = compareText(
        [r],
        [
          {'title': 'Publication', 'text': wire(r.events.first, r.pub)},
        ],
      );
      expect(results, contains('Fingerprint'));
      expect(results, contains('8 of 8'));
      vault.clear();
      await vault.open('Good password!');
      expect(vault.entries, hasLength(9));
    },
  );
  testWidgets('Project entry points and compact desktop pages', (tester) async {
    await tester.runAsync(fonts);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(820, 590);
    addTearDown(tester.view.reset);
    final folder = Directory.systemTemp.createTempSync();
    addTearDown(() => folder.deleteSync(recursive: true));
    final v = Vault(File('${folder.path}/test.origon'), cert);
    await tester.pumpWidget(Origon(v));
    await tester.pumpAndSettle();
    expect(find.text('Open project'), findsOneWidget);
    expect(find.text('New chat'), findsOneWidget);
    expect(find.text('Editor'), findsNothing);
    expect(find.byTooltip('Project brain'), findsNothing);
    for (final title in ['Hide sidebar', 'Show sidebar']) {
      await tester.tap(find.byTooltip(title));
      await tester.pumpAndSettle();
      expect(
        find.text('Open project'),
        title == 'Hide sidebar' ? findsNothing : findsOneWidget,
      );
    }
    for (final item in ['Origon credits', 'OpenAI API']) {
      await tester.tap(find.byTooltip('Choose agent'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(item).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(item).last);
      await tester.pumpAndSettle();
      expect(find.text(item), findsOneWidget);
    }
    for (final item in [
      'Sign work',
      'Prompt',
      'Vault',
      'Monitor',
      'Compare',
      'Verify',
    ]) {
      if (item != 'Prompt' && item != 'Compare') {
        await tester.tap(find.text('Tools'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text(item).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: item);
    }
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('Editor renders a source without changing CRLF', (tester) async {
    final d = Draft(
      Doc(
        'main.dart',
        'void main() {\\n}\\n'.replaceAll(r'\n', '\r\n'),
        '',
        '',
        false,
      ),
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: d.view(() {}))));
    await tester.pump(const Duration(milliseconds: 100));
    expect(d.text, d.doc.text);
    await tester.pumpWidget(const SizedBox());
    d.release();
  });
}
