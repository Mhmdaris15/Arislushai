import 'dart:io';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'audio_format.dart';
import 'vad_chunker.dart';

bool _bindingsReady = false;

/// Silero VAD v5 through sherpa-onnx, with the settings the Kotlin app was tuned with.
class SileroVadEngine implements VadEngine {
  SileroVadEngine._(this._vad);

  final sherpa.VoiceActivityDetector _vad;

  /// Loads the model, or throws if [modelPath] does not exist.
  static SileroVadEngine load(String modelPath) {
    if (!File(modelPath).existsSync()) {
      throw FileSystemException('Silero VAD model not found', modelPath);
    }
    if (!_bindingsReady) {
      sherpa.initBindings();
      _bindingsReady = true;
    }
    final vad = sherpa.VoiceActivityDetector(
      config: sherpa.VadModelConfig(
        sileroVad: sherpa.SileroVadModelConfig(
          model: modelPath,
          threshold: 0.35, // 0.5 clipped quiet word endings on the first test clip
          minSilenceDuration: 0.3,
          minSpeechDuration: 0.2,
          windowSize: 512,
          // Not enforced reliably by the VAD; VadChunker cuts long speech itself.
          maxSpeechDuration: 6,
        ),
        sampleRate: kSampleRate,
        numThreads: 1,
        debug: false,
      ),
      bufferSizeInSeconds: 60,
    );
    return SileroVadEngine._(vad);
  }

  @override
  void acceptWaveform(Float32List samples) => _vad.acceptWaveform(samples);

  @override
  bool get isSpeechDetected => _vad.isDetected();

  @override
  List<VadSegment> takeSegments() {
    final out = <VadSegment>[];
    while (!_vad.isEmpty()) {
      final seg = _vad.front();
      _vad.pop();
      out.add(VadSegment(start: seg.start, length: seg.samples.length));
    }
    return out;
  }

  @override
  void flush() => _vad.flush();

  @override
  void dispose() => _vad.free();
}
