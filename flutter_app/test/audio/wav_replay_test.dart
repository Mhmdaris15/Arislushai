import 'dart:io';
import 'dart:typed_data';

import 'package:arislushai/core/audio/audio_format.dart';
import 'package:arislushai/core/audio/wav_replay.dart';
import 'package:arislushai/core/audio/wav_writer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  setUp(() async => tmp = await Directory.systemTemp.createTemp('replay_test'));
  tearDown(() async => tmp.delete(recursive: true));

  Future<File> wav(int samples) async {
    final pcm = ByteData(samples * 2);
    for (var i = 0; i < samples; i++) {
      pcm.setInt16(i * 2, (i % 200) - 100, Endian.little);
    }
    final f = File('${tmp.path}/a.wav');
    await f.writeAsBytes([...wavHeader(samples * 2), ...pcm.buffer.asUint8List()]);
    return f;
  }

  test('yields 100 ms buffers holding every sample, in order', () async {
    final f = await wav(kSampleRate * 2 + 500);
    final buffers = await wavBuffers(f, realTime: false).toList();

    expect(buffers.first.length, kSampleRate ~/ 10);
    expect(buffers.fold<int>(0, (n, b) => n + b.length), kSampleRate * 2 + 500);
    expect(buffers.first[1], closeTo(-99 / 32768, 1e-6));
  });

  test('rejects a file that is not 16 kHz mono PCM16', () async {
    final f = File('${tmp.path}/bad.wav');
    final h = wavHeader(0);
    ByteData.sublistView(h).setUint32(24, 44100, Endian.little); // sample rate
    await f.writeAsBytes(h);

    expect(wavBuffers(f, realTime: false).toList(), throwsA(isA<FormatException>()));
  });

  test('real time takes about as long as the audio', () async {
    final f = await wav(kSampleRate ~/ 2); // 0.5 s
    final sw = Stopwatch()..start();
    await wavBuffers(f).drain<void>();

    expect(sw.elapsedMilliseconds, inInclusiveRange(350, 900));
  });
}
