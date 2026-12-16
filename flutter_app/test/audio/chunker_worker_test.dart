import 'dart:math' as math;
import 'dart:typed_data';

import 'package:arislushai/core/audio/audio_format.dart';
import 'package:arislushai/core/audio/chunker_worker.dart';
import 'package:arislushai/core/audio/vad_chunker.dart';
import 'package:flutter_test/flutter_test.dart';

/// A deterministic VAD that can run in any isolate: loud buffers are speech, and 0.3 s of
/// quiet ends a segment. Real Silero needs the native library, which unit tests do not load.
class EnergyVad implements VadEngine {
  int _pos = 0;
  int _start = -1;
  int _quiet = 0;
  bool _speaking = false;
  final _done = <VadSegment>[];

  @override
  void acceptWaveform(Float32List s) {
    var sum = 0.0;
    for (final x in s) {
      sum += x * x;
    }
    final loud = s.isNotEmpty && math.sqrt(sum / s.length) > 0.01;
    if (loud) {
      if (!_speaking) _start = _pos;
      _speaking = true;
      _quiet = 0;
    } else if (_speaking) {
      _quiet += s.length;
      if (_quiet >= secondsToSamples(0.3)) {
        _done.add(VadSegment(start: _start, length: _pos + s.length - _quiet - _start));
        _speaking = false;
      }
    }
    _pos += s.length;
  }

  @override
  bool get isSpeechDetected => _speaking;

  @override
  List<VadSegment> takeSegments() {
    final out = List.of(_done);
    _done.clear();
    return out;
  }

  @override
  void flush() {
    if (_speaking) _done.add(VadSegment(start: _start, length: _pos - _start));
    _speaking = false;
  }

  @override
  void dispose() {}
}

VadEngine energyVad() => EnergyVad();

VadEngine brokenVad() => throw StateError('model file missing');

/// 30 s of "speech" with short pauses, plus one 14 s stretch without a pause (forces cuts).
Float32List lecture() {
  const quiet = [(3.0, 3.6), (7.5, 8.2), (10.0, 10.5), (24.5, 25.3)];
  final out = Float32List(30 * kSampleRate);
  for (var i = 0; i < out.length; i++) {
    final t = i / kSampleRate;
    if (quiet.any((q) => t >= q.$1 && t < q.$2)) continue;
    // Amplitude varies so forced cuts have a quietest moment to find.
    out[i] = (0.1 + 0.2 * (0.5 + 0.5 * math.sin(t * 2.3))) * math.sin(2 * math.pi * 180 * t);
  }
  return out;
}

Iterable<Float32List> buffers(Float32List audio) sync* {
  const size = kSampleRate ~/ 10;
  for (var i = 0; i < audio.length; i += size) {
    yield Float32List.sublistView(audio, i, math.min(i + size, audio.length));
  }
}

void main() {
  test('the worker produces exactly the chunks the chunker produces on the calling isolate', () async {
    final audio = lecture();

    final direct = VadChunker(EnergyVad());
    final expected = [for (final b in buffers(audio)) ...direct.feed(b), ...direct.finish()];

    final worker = await ChunkerWorker.spawn(energyVad);
    final received = <AudioChunk>[];
    final sub = worker.chunks.listen(received.add);
    for (final b in buffers(audio)) {
      worker.feed(b);
    }
    final tail = await worker.finish();
    await sub.cancel();
    final actual = [...received, ...tail];

    expect(expected.map((c) => c.end).toSet(), {
      ChunkEnd.pause,
      ChunkEnd.forcedCut,
    }, reason: 'the audio should exercise both kinds of chunk');
    expect(actual, hasLength(expected.length));
    for (var i = 0; i < expected.length; i++) {
      expect(actual[i].index, expected[i].index);
      expect(actual[i].startSample, expected[i].startSample);
      expect(actual[i].end, expected[i].end);
      expect(actual[i].samples, expected[i].samples, reason: 'samples of chunk $i');
    }
  });

  test('reports how long its slowest step took', () async {
    final worker = await ChunkerWorker.spawn(energyVad);
    final timings = <double>[];
    final sub = worker.slowestFeedMs.listen(timings.add);
    for (final b in buffers(lecture()).take(20)) {
      worker.feed(b);
    }
    await worker.finish();
    await sub.cancel();
    expect(timings, isNotEmpty);
    expect(timings, orderedEquals([...timings]..sort()));
  });

  test('sends the speech in progress about once per second of audio', () async {
    final worker = await ChunkerWorker.spawn(energyVad);
    final tentative = <Float32List>[];
    final sub = worker.tentativeAudio.listen(tentative.add);
    for (final b in buffers(lecture())) {
      worker.feed(b);
    }
    await worker.finish();
    await sub.cancel();

    // 30 s of mostly speech: one offer per second while someone is speaking, never more.
    expect(tentative.length, inInclusiveRange(15, 30));
    expect(tentative.every((a) => a.isNotEmpty && a.length <= 12 * kSampleRate), isTrue);
  });

  test('spawn fails when the VAD cannot be created', () async {
    await expectLater(ChunkerWorker.spawn(brokenVad), throwsA(isA<StateError>()));
  });

  test('finish after kill returns nothing instead of hanging', () async {
    final worker = await ChunkerWorker.spawn(energyVad);
    worker.kill();
    expect(await worker.finish(), isEmpty);
  });
}
