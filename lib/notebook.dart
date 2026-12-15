import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'engine.dart';

// Independent, replace-on-write drafts. The signed record is never rewritten by typing.
class Notebook {
  final Vault vault;
  Notebook(this.vault);
  Directory get root => Directory(p.join(vault.file.parent.path, 'Drafts'));
  File get stagingKey => File(p.join(root.path, 'setup.key'));
  String _id(String slot) => sha256.convert(utf8.encode(slot)).toString();
  File _file(String id, {bool pending = false}) => File(
    p.join(
      root.path,
      pending || !vault.unlocked ? 'setup-$id' : '${_id(vault.pub)}-$id',
    ),
  );
  final blocked = <String>{};
  bool get writable => vault.unlocked || !vault.exists;
  void _replace(File target, List<int> data) {
    if (!root.existsSync()) {
      root.createSync(recursive: true);
      if (!Platform.isWindows)
        demand(
          Process.runSync('/bin/chmod', ['700', root.path]).exitCode == 0,
          'Cannot secure the draft folder.',
        );
    }
    final tmp = File('${target.path}.${uuid()}.tmp');
    try {
      tmp.writeAsBytesSync(data, flush: true);
      tmp.renameSync(target.path);
    } finally {
      if (tmp.existsSync()) tmp.deleteSync();
    }
  }

  // Before a user creates a vault, private OS account storage is the only available boundary.
  List<int> _temporary(String id, List<int> input, bool reading) {
    if (!stagingKey.existsSync()) {
      demand(!reading, 'The local setup key is missing.');
      _replace(stagingKey, rng(32));
    }
    final key = Hmac(
      sha256,
      stagingKey.readAsBytesSync(),
    ).convert(utf8.encode(id)).bytes;
    return crypt(reading ? 6 : 5, key, input);
  }

  void adopt() {
    if (!vault.unlocked || !stagingKey.existsSync()) return;
    for (final f in root.listSync(followLinks: false).whereType<File>()) {
      final name = p.basename(f.path);
      if (!RegExp(r'^setup-[a-f0-9]{64}$').hasMatch(name)) continue;
      final id = name.substring(6);
      final plain = _temporary(id, f.readAsBytesSync(), true);
      final dest = _file(id);
      if (!dest.existsSync()) _replace(dest, vault.draftCipher(id, plain));
      f.deleteSync();
    }
    stagingKey.deleteSync();
  }

  Obj get(String slot) {
    demand(writable, 'Unlock the vault.');
    final id = _id(slot), f = _file(id);
    if (!f.existsSync()) return {};
    try {
      final bytes = f.readAsBytesSync();
      final data = vault.unlocked
          ? vault.draftCipher(id, bytes, reading: true)
          : _temporary(id, bytes, true);
      return jsonDecode(utf8.decode(data)) as Obj;
    } catch (_) {
      blocked.add(f.path);
      throw const Notice(
        'This draft cannot be opened. The original was kept on disk.',
      );
    }
  }

  void put(String slot, Obj value) {
    demand(writable, 'Unlock the vault.');
    final id = _id(slot), f = _file(id);
    demand(!blocked.contains(f.path), 'The saved draft is unavailable.');
    if (value.isEmpty) {
      if (f.existsSync()) f.deleteSync();
      return;
    }
    final data = utf8.encode(jsonEncode(value));
    _replace(
      f,
      vault.unlocked
          ? vault.draftCipher(id, data)
          : _temporary(id, data, false),
    );
  }
}
