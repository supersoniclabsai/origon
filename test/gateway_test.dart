import 'dart:io';
import 'dart:convert';
import 'package:origon/engine.dart';
import 'package:origon/agents.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Signed task through an isolated HTTP credit pilot', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final python = Platform.isWindows ? 'python' : 'python3';
    final process = await Process.start(python, [
      '-u',
      '-c',
      """
import sys
sys.path.insert(0,'gateway')
from server import *
ledger=Ledger(sys.argv[1])
token=ledger.create('test')
ledger.grant('test',100,'test1')
httpd=ThreadingHTTPServer(('127.0.0.1',0),Handler)
httpd.ledger=ledger
httpd.model=Demo()
print(str(httpd.server_port)+' '+token)
httpd.serve_forever()
""",
      '${dir.path}/ledger',
    ]);
    addTearDown(() => process.kill());
    final config =
        (await process.stdout
                .transform(utf8.decoder)
                .transform(const LineSplitter())
                .first)
            .split(' ');
    final host = 'http://127.0.0.1:${config[0]}';
    final balance = await creditCall(host, config[1]);
    expect(balance['balance'], 100);
    final v = Vault(File('${dir.path}/vault'), '');
    await v.create('Account', 'Password example');
    final a = await v.add(
      text: 'local signed job',
      type: 'prompt',
      provider: 'Origon credits',
      model: balance['model'],
    );
    final result = await creditCall(host, config[1], record: a);
    expect(result['demo'], true);
    expect(result['balance'] + result['charged'], 100);
    await expectLater(
      creditCall(host, config[1], record: a),
      throwsA(isA<Notice>()),
    );
    final b = await creditCall(host, config[1]);
    expect(b['balance'], result['balance']);
  });
}
