import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:origon/engine.dart';

void main() {
  final root = File('Resources/freetsa.pem').readAsStringSync();
  test(
    'Old signatures, timestamp, edits, truncation, unlock, backup and linked prompts',
    () async {
      final doc = Signed(
        jsonDecode(File('test/time.json').readAsStringSync()),
        root,
      );
      expect(doc.dates, hasLength(1));
      final chat = jsonDecode(File('test/chat.json').readAsStringSync());
      expect(Signed(chat, root).rows, hasLength(3));
      chat['events'].removeLast();
      expect(() => Signed(chat, root), throwsA(isA<Notice>()));
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final v = Vault(File('${dir.path}/sample'), root);
      await v.create('Engineer', 'An óld password');
      final a = await v.add(
        type: 'prompt',
        text: 'first message',
        provider: 'OpenAI',
        model: 'test',
      );
      final signed = wire(a.events.first, a.pub);
      expect(inspectPrompt(signed)['marker'], marker(a.events.first));
      expect(() => inspectPrompt('changed $signed'), throwsA(isA<Notice>()));
      await expectLater(
        v.add(type: 'prompt', previous: a, text: 'skipped answer'),
        throwsA(isA<Notice>()),
      );
      await v.add(type: 'answer', previous: a, text: 'sample reply');
      await v.add(type: 'copy', text: 'secret', provider: 'Other');
      expect(v.file.readAsStringSync().contains('secret'), false);
      v.clear();
      await expectLater(v.open('wrong'), throwsA(isA<Notice>()));
      await v.open('An óld password');
      expect(v.entries, hasLength(2));
      File('build/dart.json').writeAsStringSync(jsonEncode(v.entries.last.raw));
      final b = Vault(File('${dir.path}/b'), root);
      await b.open('Cross-test-Açai-123', backup: File('test/legacy.origon'));
      final n = b.entries.length;
      expect(n, greaterThan(4));
      await b.add(
        text: 'A new entry with many words, /, " and é! 🎉',
        files: [
          {'name': 'demo.zip', 'bytes': 75, 'digest': 'f' * 64},
        ],
      );
      await b.file.copy('build/roundtrip.origon');
    },
  );
}
