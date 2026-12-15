import 'dart:math' as math;
import 'dart:typed_data';

import 'audio_format.dart';

/// A finished stretch of speech, in samples from the start of the recording.
class VadSegment {
  const VadSegment({required this.start, required this.length});
  final int start;
  final int length;
}

/// The voice activity detector, behind an interface so the chunking rules can be tested
/// without native code. [SileroVadEngine] is the real one.
abstract interface class VadEngine {
  void acceptWaveform(Float32List samples);

  /// True while speech is going on.
  bool get isSpeechDetected;

  /// Segments that ended since the last call, oldest first.
  List<VadSegment> takeSegments();

  /// End of input: the speech in progress becomes a final segment.
  void flush();

  void dispose();
}

enum ChunkEnd {
  /// The speaker paused (the VAD ended the segment).
  pause,

  /// Speech went on too long and the chunker cut it at a quiet moment.
  forcedCut,
}

/// A piece of speech ready for recognition.
class AudioChunk {
  const AudioChunk({
    required this.index,
    required this.startSample,
    required this.samples,
    required this.end,
  });

  final int index;
  final int startSample;
  final Float32List samples;
  final ChunkEnd end;

  Duration get start => Duration(microseconds: startSample * 1000000 ~/ kSampleRate);
  Duration get duration => Duration(microseconds: samples.length * 1000000 ~/ kSampleRate);
}

/// Turns the microphone stream into speech chunks of at most about [maxChunkSeconds].
///
/// A caption cannot appear before its chunk ends, so chunk length is the caption delay. The VAD
/// alone produced 14-18 s chunks in lectures (and does not reliably enforce its own maximum),
/// so this cuts long speech itself, at the quietest nearby moment. Ported from the Kotlin app's
/// `Pipeline.kt`, where these numbers were tuned on real lecture audio.
class VadChunker {
  VadChunker(this._vad, {this.maxChunkSeconds = 6, int ringSeconds = 90})
    : _ring = Float32List(ringSeconds * kSampleRate);

  final VadEngine _vad;
  final double maxChunkSeconds;

  // Recent audio, so chunks can be padded with context the VAD trimmed. Quiet word endings
  // were cut off without it ("я тебя люблю" became "я тебя").
  final Float32List _ring;
  int _fed = 0; // samples received so far
  int _lastEnd = 0; // end of the last emitted chunk; chunks never overlap it
  int _speechStart = -1; // start of the speech in progress, or -1
  int _nextIndex = 0;

  static final _padBefore = secondsToSamples(0.3);
  static final _padAfter = secondsToSamples(0.6);
  static final _minChunk = secondsToSamples(0.2);

  /// Samples received so far.
  int get fedSamples => _fed;

  /// Feeds the next buffer of audio and returns any chunks it completed.
  List<AudioChunk> feed(Float32List samples) {
    _store(samples);
    _vad.acceptWaveform(samples);
    final out = _drainVad();
    final cut = _checkLongSpeech();
    if (cut != null) out.add(cut);
    return out;
  }

  /// The speech in progress since the last chunk, at most the last [maxSeconds], for a tentative caption.
  /// Null when nobody is speaking.
  Float32List? inProgressAudio({double maxSeconds = 12}) {
    if (!_vad.isSpeechDetected || _speechStart < 0) return null;
    final from = math.max(math.max(_speechStart - _padBefore, _lastEnd), _fed - secondsToSamples(maxSeconds));
    final out = _slice(from, _fed);
    return out.isEmpty ? null : out;
  }

  /// End of the recording: returns the speech that was still in progress.
  List<AudioChunk> finish() {
    _vad.flush();
    return _drainVad();
  }

  void _store(Float32List samples) {
    final cap = _ring.length;
    var pos = _fed % cap;
    for (final s in samples) {
      _ring[pos] = s;
      if (++pos == cap) pos = 0;
    }
    _fed += samples.length;
  }

  List<AudioChunk> _drainVad() {
    final out = <AudioChunk>[];
    for (final seg in _vad.takeSegments()) {
      final from = math.max(seg.start - _padBefore, _lastEnd);
      final chunk = _slice(from, seg.start + seg.length + _padAfter);
      _speechStart = -1;
      // Nearly empty = forced cuts already covered this segment; do not decode it twice.
      if (chunk.length < _minChunk) continue;
      _lastEnd = from + chunk.length;
      out.add(_emit(from, chunk, ChunkEnd.pause));
    }
    return out;
  }

  AudioChunk? _checkLongSpeech() {
    if (!_vad.isSpeechDetected) {
      _speechStart = -1;
      return null;
    }
    if (_speechStart < 0) _speechStart = math.max(_fed - kSampleRate ~/ 2, _lastEnd);
    if (_fed - _speechStart < secondsToSamples(maxChunkSeconds)) return null;

    final cut = _quietestPoint(_fed - secondsToSamples(2.5), _fed - secondsToSamples(0.3));
    final from = math.max(_speechStart - _padBefore, _lastEnd);
    final chunk = _slice(from, cut);
    if (chunk.isEmpty) return null;
    _lastEnd = from + chunk.length;
    _speechStart = _lastEnd;
    return _emit(from, chunk, ChunkEnd.forcedCut);
  }

  /// Centre of the lowest-energy 100 ms frame in [lo, hi): the least likely place to be inside a word.
  int _quietestPoint(int lo, int hi) {
    const frame = kSampleRate ~/ 10;
    var best = hi;
    var bestEnergy = double.infinity;
    // Start at least 1 s into the speech so a chunk is never a fragment.
    for (var s = math.max(lo, _speechStart + kSampleRate); s + frame <= hi; s += frame ~/ 2) {
      var e = 0.0;
      for (final x in _slice(s, s + frame)) {
        e += x * x;
      }
      if (e < bestEnergy) {
        bestEnergy = e;
        best = s + frame ~/ 2;
      }
    }
    return best;
  }

  Float32List _slice(int from, int to) {
    final cap = _ring.length;
    final lo = math.max(math.max(from, _fed - cap), 0);
    final hi = math.min(to, _fed);
    if (hi <= lo) return Float32List(0);
    final out = Float32List(hi - lo);
    var p = lo % cap;
    for (var i = 0; i < out.length; i++) {
      out[i] = _ring[p];
      if (++p == cap) p = 0;
    }
    return out;
  }

  AudioChunk _emit(int start, Float32List samples, ChunkEnd end) =>
      AudioChunk(index: _nextIndex++, startSample: start, samples: samples, end: end);
}
