import 'dart:io';
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:origon/brain.dart';
import 'package:origon/engine.dart';
import 'package:origon/desktop.dart';
import 'package:origon/main.dart';
import 'package:origon/provenance.dart';
import 'visual_test.dart' show fonts, readmePreviewSize;

void main() {
  testWidgets(
    'Project signatures, private statements, file proof and verification work at desktop and compact sizes',
    (t) async {
      t.view.physicalSize = readmePreviewSize;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final temp = Directory.systemTemp.createTempSync('proof-ui');
      addTearDown(() => temp.deleteSync(recursive: true));
      final root = (Directory(
        '${temp.path}/Rhythm',
      )..createSync()).resolveSymbolicLinksSync();
      writeDoc(root, 'README.md', '# Rhythm\nIdentify songs by the beat.');
      writeDoc(
        root,
        'src/tempo.dart',
        'int tempo(int interval)=>60000~/interval;',
      );
      late Vault vault;
      await t.runAsync(() async {
        vault = Vault(
          File('${temp.path}/workspace'),
          File('Resources/freetsa.pem').readAsStringSync(),
        );
        await fonts();
        await vault.create('Alex Rivera', 'local demo profile');
      });
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(key: key, child: Origon(vault)));
      final dynamic desk = t.state(find.byType(Desk));
      await t.runAsync(() async {
        desk.autoGit = false;
        await desk.loadFolder(root);
      });
      await t.pumpAndSettle();
      desk.nav('Workspace');
      await t.pumpAndSettle();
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

      Future<void> tap(String name) async {
        await t.tap(find.text(name).last);
        await t.pumpAndSettle();
      }

      await tap('Rhythm');
      await tap('Project signatures');
      await shot('proof-empty');
      await tap('Sign project');
      await shot('proof-prompt');
      await tap('Cancel');
      expect(vault.entries, isEmpty);
      await t.runAsync(() async {
        await desk.projectLog.capture(root);
        final doc = writeDoc(root, 'plan.md', '# Test a four beat pattern.');
        final event = await vault.add(
          title: doc.path,
          text: doc.text,
          request: jsonEncode({'scope': scope(root)}),
          files: [
            {
              'name': doc.name,
              'digest': doc.hash,
              'bytes': utf8.encode(doc.text).length,
            },
          ],
        );
        await desk.projectLog.capture(root, trigger: 'editor', source: event);
        final request = await vault.add(
          type: 'prompt',
          title: 'Tempo tests',
          text: 'Cover slow tap sequences.',
          request: jsonEncode({'scope': scope(root)}),
        );
        writeDoc(root, 'test/tempo.dart', 'void main() {}');
        final answer = await vault.add(
          type: 'answer',
          previous: request,
          text: 'Added a tempo test.',
        );
        await desk.projectLog.capture(root, trigger: 'agent', source: answer);
      });
      desk.redraw();
      await t.pumpAndSettle();
      late Future<void> version;
      await t.runAsync(() async {
        version = ProjectProofUI(desk).signProject();
      });
      await t.pumpAndSettle();
      await t.enterText(
        find.byType(EditableText).last,
        'I chose relative intervals so a slower tempo still matches.',
      );
      await t.tap(find.text('Sign version').last);
      await t.pump();
      await t.runAsync(() => version.timeout(const Duration(seconds: 25)));
      expect(desk.busy, isNull);
      await shot('project-signatures');
      expect(versionsFor(vault, root), hasLength(4));
      await tap('Export certificate');
      await shot('proof-export');
      await tap('Cancel');
      await tap('Prove one file');
      await tap('src/tempo.dart');
      await shot('proof-one');
      await tap('Cancel');
      await tap('v2');
      expect(find.text('Open signed file'), findsOneWidget);
      expect(find.text('Rhythm · v2'), findsOneWidget);
      await tap('v4');
      t.view.physicalSize = const Size(756, 570);
      desk.zoom = 1.25;
      desk.redraw();
      await shot('proof-small');
      final history = versionsFor(vault, root);
      final raw = exportProject(
        vault,
        history.first,
        Disclosure.file,
        index: 2,
        includeNote: true,
      );
      final data = jsonDecode(raw['payload']);
      data['versions'].removeAt(1);
      expect(
        () => ProjectProof(vault.projectProof(data), vault.cert),
        throwsA(isA<Notice>()),
      );
      desk.publicProof = ProjectProof(raw, vault.cert);
      desk.nav('Proof');
      await shot('proof-small-check');
      t.view.physicalSize = readmePreviewSize;
      desk.zoom = 1.0;
      desk.redraw();
      await shot('proof-check');
      await tap('Compare key');
      await t.enterText(find.byType(EditableText).last, 'wrong key');
      await t.pumpAndSettle();
      expect(find.text('Different signing key'), findsOneWidget);
      await t.enterText(find.byType(EditableText).last, vault.pub);
      await t.pumpAndSettle();
      expect(find.text('Signing key matches'), findsOneWidget);
      await tap('Done');
      desk.nav('Vault');
      await t.pumpAndSettle();
      await tap('Rhythm · Project signatures');
      expect(find.text('Rhythm · v4'), findsOneWidget);
      if (!Platform.isWindows) {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(
          desktop,
          (call) async => call.method == 'open'
              ? ['test/fixtures/Rhythm/Rhythm.origon.json']
              : null,
        );
        addTearDown(() => messenger.setMockMethodCallHandler(desktop, null));
        desk.nav('Verify');
        await t.pumpAndSettle();
        await t.runAsync(() async {
          await desk.verifyFile();
        });
        await shot('proof-example');
        expect(desk.publicProof.version.stamped, isNotNull);
        expect(find.text('Signing name · Origon Demo'), findsOneWidget);
        expect(find.text('README.md'), findsOneWidget);
        expect(
          find.text('2 linked versions · 2 with verified timestamps'),
          findsOneWidget,
        );
      }
      await t.pumpWidget(const SizedBox());
    },
  );
}
