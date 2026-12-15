import 'dart:typed_data';

/// Speech recognition, behind an interface so the worker can be tested without native code.
/// [GigaAmEngine] is the real one.
abstract interface class AsrEngine {
  /// Russian text for 16 kHz mono audio. Blocks until done.
  String transcribe(Float32List samples);

  void dispose();
}

/// Creates the engine inside the worker isolate. It must be a closure that can be sent to another
/// isolate: capture only plain values such as the model folder.
typedef AsrFactory = AsrEngine Function();

/// One recognised chunk of speech.
class Caption {
  const Caption({
    required this.index,
    required this.startSample,
    required this.lengthSamples,
    required this.text,
    required this.decodeMs,
    this.translations = const {},
  });

  /// The chunk's index ([AudioChunk.index]).
  final int index;
  final int startSample;
  final int lengthSamples;

  /// Russian text; empty when the chunk held no words.
  final String text;

  /// How long recognition took.
  final double decodeMs;

  /// Language code → translated text, filled in after recognition.
  final Map<String, String> translations;

  Caption withTranslations(Map<String, String> t) => Caption(
    index: index,
    startSample: startSample,
    lengthSamples: lengthSamples,
    text: text,
    decodeMs: decodeMs,
    translations: t,
  );
}
