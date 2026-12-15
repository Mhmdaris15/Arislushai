import 'dart:io';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../audio/audio_format.dart';
import 'asr_engine.dart';

// Dart statics are per isolate, and recognition runs in its own isolate, so it loads the bindings itself.
bool _bindingsReady = false;

/// GigaAM v3 Russian transducer (Sber, MIT) through sherpa-onnx, set up like the Kotlin app's `Models.kt`:
/// int8 encoder, 80-dim features, greedy search, 4 threads.
class GigaAmEngine implements AsrEngine {
  GigaAmEngine._(this._recognizer);

  final sherpa.OfflineRecognizer _recognizer;

  /// Loads the pack in [packDir] (the `giga-v3-transducer` folder). Throws if a file is missing.
  static GigaAmEngine load(String packDir, {int threads = 4}) {
    String file(String name) {
      final path = '$packDir/$name';
      if (!File(path).existsSync()) throw FileSystemException('GigaAM file not found', path);
      return path;
    }

    if (!_bindingsReady) {
      sherpa.initBindings();
      _bindingsReady = true;
    }
    final config = sherpa.OfflineRecognizerConfig(
      feat: const sherpa.FeatureConfig(sampleRate: kSampleRate, featureDim: 80),
      model: sherpa.OfflineModelConfig(
        transducer: sherpa.OfflineTransducerModelConfig(
          encoder: file('encoder.int8.onnx'),
          decoder: file('decoder.onnx'),
          joiner: file('joiner.onnx'),
        ),
        tokens: file('tokens.txt'),
        numThreads: threads,
        debug: false,
        modelType: 'nemo_transducer',
      ),
    );
    return GigaAmEngine._(sherpa.OfflineRecognizer(config));
  }

  @override
  String transcribe(Float32List samples) {
    final stream = _recognizer.createStream();
    try {
      stream.acceptWaveform(samples: samples, sampleRate: kSampleRate);
      _recognizer.decode(stream);
      return _recognizer.getResult(stream).text.trim();
    } finally {
      stream.free();
    }
  }

  @override
  void dispose() => _recognizer.free();
}
