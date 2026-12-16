import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:origon/agents.dart';
import 'package:origon/brain.dart';
import 'package:origon/engine.dart';
import 'package:origon/monitor.dart';
import 'package:origon/provenance.dart';
import 'package:origon/trace.dart';

const original = '''int interval(List<int> beats, int limit) {
  var total = 0;
  for (var i = 1; i < beats.length; i++) {
    final gap = beats[i] - beats[i - 1];
    if (gap > limit) continue;
    total += gap * gap;
  }
  return total;
}''';
const sample = '''for(var k=1;k<ticks.length;k++){
 // supplied by a different caller
 final delta=ticks[k]-ticks[k-1];
 if(delta>maxMs) continue;
 sum+=delta*delta + 1;
}''';
String report(Vault v, String text) => compareText(v.entries, [
  {'title': 'Review', 'text': text},
]);

void main() {
  final cert = File('Resources/freetsa.pem').readAsStringSync();
  late Directory tmp;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync();
  });
  tearDown(() => tmp.deleteSync(recursive: true));
  Future<Vault> create() async {
    final v = Vault(File('${tmp.path}/sample'), cert);
    await v.create('Studio', 'A synthetic password');
    return v;
  }

  test(
    'Only the model name reaches preflight. Remote targets never see a prompt',
    () async {
      final vault = await create();
      final r = await vault.add(
        type: 'prompt',
        provider: 'Ollama',
        model: 'alias',
        text: 'A private\r\nquestion.',
      );
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var remoteAlias = true;
      final seen = <String>[];
      final bodies = <Obj>[];
      server.listen((req) async {
        seen.add(req.uri.path);
        bodies.add(jsonDecode(await utf8.decoder.bind(req).join()));
        req.response.write(
          jsonEncode(
            req.uri.path == '/api/show'
                ? {
                    if (remoteAlias) 'remote_model': 'alias',
                    'model_info': {'general.architecture': 'llama'},
                    'modelfile': 'FROM /models/blobs/sha256-${'d' * 64}\n',
                  }
                : {
                    'message': {'content': 'Local response'},
                  },
          ),
        );
        await req.response.close();
      });
      final parent = HttpOverrides.current;
      final pool = [for (var i = 0; i < 3; i++) HttpClient()];
      await HttpOverrides.runZoned(
        () async {
          await expectLater(
            remote(r, Job('Ollama', '', false), '', ollamaOnly: true),
            throwsA(isA<Notice>()),
          );
          expect(seen, ['/api/show']);
          expect(bodies.single, {'model': 'alias'});
          remoteAlias = false;
          final (reply, _, _) = await remote(
            r,
            Job('Ollama', '', false),
            '',
            ollamaOnly: true,
          );
          expect(reply, 'Local response');
          expect(seen, ['/api/show', '/api/show', '/api/chat']);
          final sent = bodies.last['messages'].single['content'];
          expect(sent, wire(r.events.first, r.pub));
          expect(inspectPrompt(sent)['marker'], marker(r.events.first));
        },
        createHttpClient: (_) {
          return pool.removeLast()
            ..connectionFactory = (uri, host, port) {
              expect(uri.host, '127.0.0.1');
              expect(uri.port, 11434);
              expect(host, isNull);
              return Socket.startConnect(
                InternetAddress.loopbackIPv4,
                server.port,
              );
            };
        },
      );
      expect(HttpOverrides.current, parent);
    },
  );
  test(
    'Renamed fragment, comment, spacing, extra expression and negative controls',
    () {
      final source = codeShapes(original);
      final hit = codeOverlap(source, codeShapes(sample));
      expect(hit?.span, greaterThanOrEqualTo(24));
      expect(codeOverlap(source, codeShapes('void main(){}')), isNull);
      expect(
        codeOverlap(
          source,
          codeShapes(
            'int main(){var t = make();while(t.active()){t.close();t=other();}return t.id;}',
          ),
        ),
        isNull,
      );
      expect(
        codeOverlap(codeShapes('x();' * 200), codeShapes('y();' * 200)),
        isNull,
      );
      expect(
        codeShapes(
          'I really like designing a beautiful new thing for a project. ' * 30,
        ),
        isEmpty,
      );
    },
  );

  test(
    'Review marks round-trip, survive partial copies and disappear on trim',
    () {
      const id = '00a34567890123456789cdef';
      final marked = reviewCopy('$original\r\n$original', id);
      expect(locators(marked.split('\r\n').last), {id});
      expect(unmark(marked), '$original\r\n$original');
      expect(
        locators(marked.split('\n').map((s) => s.trimRight()).join('\n')),
        isEmpty,
      );
      expect(markProse(original, id), original);
      expect(
        markProse('Read https://example.org and write a review', id),
        isNot(contains('\u2063')),
      );
      expect(
        markProse('Generate an example in `dart` please', id),
        isNot(contains('\u2063')),
      );
    },
  );

  test(
    'A copied prompt tag is a lead even when the original wording is gone',
    () async {
      final v = await create();
      const text = 'Compare os últimos tempos de cada entrada.';
      final id = hex(rng(12));
      final marked = markProse(text, id);
      expect(locators(marked), {id});
      expect(unmark(marked), text);
      final r = await v.add(
        type: 'prompt',
        provider: 'Test',
        text: marked,
        request: jsonEncode({'watermark': id}),
      );
      expect(messageBody(r.first), text);
      final sent = wire(r.events.first, v.pub);
      expect(locators(sent), {id});
      expect(() => inspectPrompt(unmark(sent)), throwsA(isA<Notice>()));
      final pasted = marked.split(' ').first + ' Unrelated body.';
      expect(report(v, pasted), contains('locator only'));
      expect(report(v, pasted), isNot(contains('Exact')));
      expect(report(v, unmark(pasted)), contains('No matches'));
    },
  );

  test(
    'Signed answer binds copied blocks and previous prompt. Offline verifier rejects changes',
    () async {
      final v = await create();
      final prompt = await v.add(
        type: 'prompt',
        provider: 'Test',
        text: 'Compare beats by interval.',
      );
      const response =
          'Here is the code.\n```dart\n$original\n```\n\n```\n  <a> & b\n```';
      final answer = await v.add(
        type: 'answer',
        previous: prompt,
        text: response,
      );
      expect(answer.rows.last['files'], [
        textArtifact('response.txt', response),
        textArtifact('block-1.dart', original),
        textArtifact('block-2.txt', '  <a> & b'),
      ]);
      expect(
        report(v, original),
        contains('Exact SHA-256 match · block-1.dart'),
      );
      final result = report(v, sample);
      expect(result, contains('Similar code'));
      expect(result, contains('Linked prompt · ${prompt.hash}'));
      expect(result, isNot(contains('Exact')));
      expect(
        report(v, reviewCopy('other', answer.hash.substring(0, 24))),
        contains('locator only'),
      );
      final file = File('${tmp.path}/record.json')
        ..writeAsStringSync(jsonEncode(answer.raw));
      final block = File('${tmp.path}/renamed.dart');
      Future<int> check(String content) async {
        block.writeAsStringSync(content);
        final check = await Process.run('node', [
          'verify.mjs',
          file.path,
          v.pub,
          '--file',
          block.path,
        ]);
        return check.exitCode;
      }

      expect(await check(original), 0);
      expect(await check('$original '), isNonZero);
      final modified = jsonDecode(file.readAsStringSync());
      final last = modified['events'].last;
      last['payload'] = (last['payload'] as String).replaceFirst(
        'block-1.dart',
        'block-9.dart',
      );
      file.writeAsStringSync(jsonEncode(modified));
      expect(await check(original), isNonZero);
    },
  );

  test(
    'Changed file index stays in the encrypted vault and survives a restart',
    () async {
      final v = await create();
      final root = Directory('${tmp.path}/Aster')..createSync();
      final f = File('${root.path}/beats.dart')..writeAsStringSync(original);
      final log = ProjectLog(v);
      final first = (await log.capture(root.resolveSymbolicLinksSync()))!;
      final proof = exportProject(v, first, Disclosure.all);
      expect(jsonEncode(proof), isNot(contains('shapes')));
      expect(jsonEncode(first.record.raw), isNot(contains('shapes')));
      f.writeAsStringSync('void main(){}');
      await log.capture(root.resolveSymbolicLinksSync());
      v.clear();
      await v.open('A synthetic password');
      expect(report(v, sample), contains('beats.dart · Similar code'));
      expect(report(v, sample), contains(first.event));
      expect(report(v, original), contains('Exact SHA-256 match · beats.dart'));
    },
  );

  test(
    'Ollama restriction blocks CLI, API, credit and remote aliases before inference',
    () {
      for (final name in [
        'OpenAI API',
        'Anthropic API',
        'Codex',
        'Origon credits',
        'Other',
      ]) {
        expect(() => checkRoute(name, true), throwsA(isA<Notice>()));
        checkRoute(name, false);
      }
      checkRoute('Ollama', true);
      final config = {
        'model_info': {'general.architecture': 'llama'},
        'modelfile': '# Model\nFROM /models/blobs/sha256-${'b' * 64}\n',
      };
      checkLocalModel('llama', config);
      expect(() => checkLocalModel('alias', {}), throwsA(isA<Notice>()));
      expect(
        () => checkLocalModel('alias', {
          ...config,
          'remote_host': 'https://example.org',
        }),
        throwsA(isA<Notice>()),
      );
      expect(
        () => checkLocalModel('alias:cloud', config),
        throwsA(isA<Notice>()),
      );
    },
  );
}
