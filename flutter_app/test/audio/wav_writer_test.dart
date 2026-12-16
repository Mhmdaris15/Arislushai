import 'dart:io';
import 'dart:typed_data';

import 'package:arislushai/core/audio/audio_format.dart';
import 'package:arislushai/core/audio/wav_writer.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List pcm(List<int> samples) {
  final b = ByteData(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    b.setInt16(i * 2, samples[i], Endian.little);
  }
  return b.buffer.asUint8List();
}

int u32(Uint8List bytes, int offset) => ByteData.sublistView(bytes).getUint32(offset, Endian.little);

void main() {
  late Directory tmp;
  setUp(() async => tmp = await Directory.systemTemp.createTemp('wav_test'));
  tearDown(() async => tmp.delete(recursive: true));

  group('pcm16ToFloat32', () {
    test('maps the PCM16 range to [-1, 1)', () {
      final f = pcm16ToFloat32(pcm([0, 32767, -32768, 16384]));
      expect(f, hasLength(4));
      expect(f[0], 0);
      expect(f[1], closeTo(1, 1e-4));
      expect(f[2], -1);
      expect(f[3], closeTo(0.5, 1e-4));
    });
  });

  group('Pcm16Aligner', () {
    test('holds back a split sample and joins it to the next chunk', () {
      final a = Pcm16Aligner();
      final whole = pcm([1000, -2000, 3000]); // 6 bytes
      final first = a.align(Uint8List.sublistView(whole, 0, 3));
      final second = a.align(Uint8List.sublistView(whole, 3));
      expect(first, hasLength(2));
      expect(second, hasLength(4));
      expect(pcm16ToFloat32(Uint8List.fromList([...first, ...second])), pcm16ToFloat32(whole));
    });

    test('an empty chunk keeps the pending byte', () {
      final a = Pcm16Aligner();
      expect(a.align(Uint8List.fromList([1])), isEmpty);
      expect(a.align(Uint8List(0)), isEmpty);
      expect(a.align(Uint8List.fromList([2])), [1, 2]);
    });
  });

  group('WavWriter', () {
    test('writes a valid 16 kHz mono PCM16 header and the audio', () async {
      final file = File('${tmp.path}/a/audio.wav');
      final w = await WavWriter.create(file);
      await w.write(pcm([1, 2, 3]));
      await w.write(pcm([4]));
      expect(w.dataBytes, 8);
      await w.close();

      final bytes = await file.readAsBytes();
      expect(bytes, hasLength(44 + 8));
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(bytes.sublist(8, 16)), 'WAVEfmt ');
      expect(u32(bytes, 4), 36 + 8);
      expect(u32(bytes, 24), 16000);
      expect(u32(bytes, 40), 8);
      expect(bytes.sublist(44), [
        ...pcm([1, 2, 3]),
        ...pcm([4]),
      ]);
    });

    test('reports its duration from the bytes written', () async {
      final w = await WavWriter.create(File('${tmp.path}/d.wav'));
      await w.write(Uint8List(kSampleRate * kBytesPerSample * 3 ~/ 2)); // 1.5 s
      expect(w.duration, const Duration(milliseconds: 1500));
      await w.close();
    });

    test('rejects half samples', () async {
      final w = await WavWriter.create(File('${tmp.path}/h.wav'));
      expect(() => w.write(Uint8List(3)), throwsArgumentError);
      await w.close();
    });

    test('repairHeader recovers the audio of a file whose header was never patched', () async {
      // What a crash leaves behind: the zero-size header, then raw audio (here with a half sample).
      final file = File('${tmp.path}/crash.wav');
      await file.writeAsBytes([
        ...wavHeader(0),
        ...pcm([7, 8, 9]),
        0x55,
      ]);

      expect(await WavWriter.repairHeader(file), 6);
      final bytes = await file.readAsBytes();
      expect(u32(bytes, 40), 6);
      expect(u32(bytes, 4), 36 + 6);
    });
  });
}
