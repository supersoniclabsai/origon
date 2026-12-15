import 'dart:io';
import 'dart:ui' as ui;
import 'package:crypto/crypto.dart';
import 'engine.dart';

// An approximate local search aid. Exact file verification always uses SHA-256.
Future<String?> visualPrint(String path, Obj file) async {
  if (!RegExp(r'\.(png|jpe?g|webp)$', caseSensitive: false).hasMatch(path) ||
      file['bytes'] > 12 * 1024 * 1024)
    return null;
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? image;
  ui.Codec? codec;
  ui.Image? frame;
  try {
    if (File(path).resolveSymbolicLinksSync() != path) return null;
    final bytes = await File(path).readAsBytes();
    if (sha256.convert(bytes).toString() != file['digest']) return null;
    buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    image = await ui.ImageDescriptor.encoded(buffer);
    if (image.width * image.height > 24000000 ||
        image.width < 9 ||
        image.height < 9)
      return null;
    codec = await image.instantiateCodec(targetWidth: 144, targetHeight: 144);
    if (codec.frameCount != 1) return null;
    frame = (await codec.getNextFrame()).image;
    if (frame.width != 144 || frame.height != 144) return null;
    final data = await frame.toByteData();
    if (data == null) return null;
    final luma = List<int>.filled(81, 0);
    for (int y = 0; y < 144; y++) {
      for (int x = 0; x < 144; x++) {
        final i = (y * 144 + x) * 4;
        luma[(y ~/ 16) * 9 + x ~/ 16] +=
            3 * data.getUint8(i) +
            6 * data.getUint8(i + 1) +
            data.getUint8(i + 2);
      }
    }
    final code = List<int>.filled(16, 0);
    int signal = 0, ones = 0;
    for (int i = 0; i < 128; i++) {
      final cell = ((i % 64) ~/ 8) * 9 + i % 8;
      final delta = luma[cell] - luma[cell + (i < 64 ? 1 : 9)];
      if (delta.abs() > 6 * 2560) signal++;
      if (delta > 0) {
        code[i ~/ 8] |= 1 << (i % 8);
        ones++;
      }
    }
    if (signal < 28 || ones < 18 || ones > 110) return null;
    return hex(code);
  } catch (_) {
    return null;
  } finally {
    frame?.dispose();
    codec?.dispose();
    image?.dispose();
    buffer?.dispose();
  }
}

int visualDistance(String one, String other) {
  int diff = 0;
  for (int i = 0; i < 32; i++) {
    final n = int.parse(one[i], radix: 16) ^ int.parse(other[i], radix: 16);
    diff += const [0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4][n];
  }
  return diff;
}

Future<({Obj? match, bool exact})> findFingerprint(
  String path,
  List<Obj> files,
) async {
  final sample = await fingerprintFile(path);
  final found = files
      .where(
        (e) => e['digest'] == sample['digest'] && e['bytes'] == sample['bytes'],
      )
      .firstOrNull;
  if (found != null) return (match: found, exact: true);
  final key = await visualPrint(path, sample);
  int best = 11;
  Obj? closest;
  if (key != null) {
    for (final item in files) {
      if (item['visual'] == null) continue;
      final distance = visualDistance(item['visual'], key);
      if (distance < best) {
        best = distance;
        closest = item;
      }
    }
  }
  return (match: closest, exact: false);
}
