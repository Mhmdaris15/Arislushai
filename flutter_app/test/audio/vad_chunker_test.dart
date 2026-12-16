import 'dart:math' as math;
import 'dart:typed_data';

import 'package:arislushai/core/audio/audio_format.dart';
import 'package:arislushai/core/audio/vad_chunker.dart';
import 'package:flutter_test/flutter_test.dart';

/// A scripted VAD: the test says when speech is "detected" and which segments finish.
class FakeVad implements VadEngine {
  bool speaking = false;
  final _done = <VadSegment>[];
  int accepted = 0;
  bool flushed = false;

  void finishSegment(int start, int length) => _done.add(VadSegment(start: start, length: length));

  @override
  void acceptWaveform(Float32List samples) => accepted += samples.length;
  @override
  bool get isSpeechDetected => speaking;
  @override
  List<VadSegment> takeSegments() {
    final out = List.of(_done);
    _done.clear();
    return out;
  }

  @override
  void flush() => flushed = true;
  @override
  void dispose() {}
}

const sr = kSampleRate;
const feedSize = sr ~/ 10; // the recorder delivers ~100 ms buffers

/// Loud "speech" (a tone) everywhere except the quiet ranges given in seconds.
Float32List audio(double seconds, {List<(double, double)> quiet = const []}) {
  final out = Float32List((seconds * sr).round());
  for (var i = 0; i < out.length; i++) {
    final t = i / sr;
    final silent = quiet.any((q) => t >= q.$1 && t < q.$2);
    out[i] = silent ? 0 : 0.3 * math.sin(2 * math.pi * 220 * t);
  }
  return out;
}

List<AudioChunk> feedAll(VadChunker c, Float32List samples, {void Function(int fed)? beforeEach}) {
  final out = <AudioChunk>[];
  for (var i = 0; i < samples.length; i += feedSize) {
    beforeEach?.call(i);
    out.addAll(c.feed(Float32List.sublistView(samples, i, math.min(i + feedSize, samples.length))));
  }
  return out;
}

void main() {
  test('a finished VAD segment becomes one chunk, padded 0.3 s before and 0.6 s after', () {
    final vad = FakeVad();
    final c = VadChunker(vad);
    final chunks = feedAll(
      c,
      audio(5),
      beforeEach: (fed) {
        if (fed == 4 * sr) vad.finishSegment(sr, 2 * sr); // speech from 1.0 s to 3.0 s
      },
    );

    expect(chunks, hasLength(1));
    final ch = chunks.single;
    expect(ch.index, 0);
    expect(ch.end, ChunkEnd.pause);
    expect(ch.startSample, secondsToSamples(0.7));
    expect(ch.samples.length, secondsToSamples(0.3 + 2 + 0.6));
    expect(vad.accepted, 5 * sr);
  });

  test('continuous speech is cut by the chunker into pieces of about 6 s at most', () {
    final vad = FakeVad()..speaking = true;
    final c = VadChunker(vad);
    final chunks = feedAll(c, audio(30));

    expect(chunks.length, greaterThanOrEqualTo(5));
    for (final ch in chunks) {
      expect(ch.end, ChunkEnd.forcedCut);
      expect(ch.duration.inMilliseconds, lessThanOrEqualTo(6100), reason: 'chunk ${ch.index}');
      expect(ch.duration.inMilliseconds, greaterThanOrEqualTo(1000), reason: 'chunk ${ch.index}');
    }
  });

  test('chunks never overlap and leave no gap during continuous speech', () {
    final vad = FakeVad()..speaking = true;
    final chunks = feedAll(VadChunker(vad), audio(30));
    for (var i = 1; i < chunks.length; i++) {
      final prev = chunks[i - 1];
      expect(chunks[i].startSample, prev.startSample + prev.samples.length);
      expect(chunks[i].index, prev.index + 1);
    }
  });

  test('a forced cut lands in a quiet moment rather than mid-word', () {
    final vad = FakeVad()..speaking = true;
    // Speech is detected from the first buffer, so it starts at 0 s and the first cut is due at ~6 s.
    // The only quiet moment in the search window (last 2.5 s before the cut, minus 0.3 s) is 4.0-4.2 s.
    final chunks = feedAll(VadChunker(vad), audio(7, quiet: [(4.0, 4.2)]));

    expect(chunks, isNotEmpty);
    final cutSec = samplesToSeconds(chunks.first.startSample + chunks.first.samples.length);
    expect(cutSec, inInclusiveRange(4.0, 4.2));
  });

  test('a VAD segment already covered by forced cuts is not emitted twice', () {
    final vad = FakeVad()..speaking = true;
    final c = VadChunker(vad);
    final forced = feedAll(c, audio(13));
    final covered = forced.last.startSample + forced.last.samples.length;

    vad.speaking = false;
    vad.finishSegment(0, covered - secondsToSamples(0.6)); // ends where the cuts already reached
    final late = c.feed(Float32List(feedSize));

    for (final ch in late) {
      expect(ch.startSample, greaterThanOrEqualTo(covered));
    }
  });

  test('finish flushes the VAD and emits the speech still in progress', () {
    final vad = FakeVad();
    final c = VadChunker(vad);
    feedAll(c, audio(3));
    vad.finishSegment(secondsToSamples(1), secondsToSamples(2));
    final last = c.finish();

    expect(vad.flushed, isTrue);
    expect(last, hasLength(1));
    expect(last.single.startSample, secondsToSamples(0.7));
  });

  group('inProgressAudio', () {
    test('returns the speech so far, at most 12 s, ending now', () {
      final vad = FakeVad()..speaking = true;
      final c = VadChunker(vad, maxChunkSeconds: 30); // no forced cuts in this test
      final a = audio(20);
      feedAll(c, a);
      final now = c.inProgressAudio()!;

      expect(now.length, secondsToSamples(12));
      expect(now.last, a.last);
      expect(c.inProgressAudio(maxSeconds: 2)!.length, secondsToSamples(2));
    });

    test('is null when nobody is speaking', () {
      final vad = FakeVad();
      final c = VadChunker(vad);
      feedAll(c, audio(3));

      expect(c.inProgressAudio(), isNull);
    });

    test('starts where the last chunk ended', () {
      final vad = FakeVad()..speaking = true;
      final c = VadChunker(vad);
      final chunks = feedAll(c, audio(8));
      final last = chunks.last;

      expect(c.inProgressAudio()!.length, c.fedSamples - (last.startSample + last.samples.length));
    });
  });
}
