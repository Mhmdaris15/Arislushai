import 'package:flutter/foundation.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

/// Russian → another language, behind an interface so the rules can be tested without ML Kit.
abstract interface class Translator {
  /// [target] is a code from `kTranslationLanguages` ('en', 'id').
  Future<String> translate(String ru, String target);

  /// Downloads the language packs [target] needs, if missing (about 30 MB each, once).
  Future<void> ensurePack(String target);
}

/// Translates each caption into the languages that are switched on, and only those.
class TranslationService {
  TranslationService(this._translator, this._targets);

  final Translator _translator;

  /// Read for every caption, so a switch takes effect from the next one.
  final Set<String> Function() _targets;

  /// Language code → text. A language that fails is left out; the others still come.
  Future<Map<String, String>> translateAll(String ru) async {
    final text = ru.trim();
    final targets = _targets();
    if (text.isEmpty || targets.isEmpty) return const {};
    final results = await Future.wait([
      for (final t in targets)
        _translator.translate(text, t).then<(String, String)?>((s) => (t, s)).catchError((Object e) {
          debugPrint('Translation to $t failed: $e');
          return null;
        }),
    ]);
    return {for (final r in results.nonNulls) r.$1: r.$2};
  }

  Future<void> ensurePacks() async {
    for (final t in _targets()) {
      await _translator.ensurePack(t);
    }
  }
}

/// Google ML Kit on-device translation, as in the Kotlin app. Text never leaves the phone; only the language
/// packs are downloaded, from Google, once.
class MlKitTranslator implements Translator {
  final _translators = <String, OnDeviceTranslator>{};
  final _models = OnDeviceTranslatorModelManager();

  static TranslateLanguage _lang(String code) => switch (code) {
    'en' => TranslateLanguage.english,
    'id' => TranslateLanguage.indonesian,
    _ => throw ArgumentError.value(code, 'code', 'not a translation language'),
  };

  @override
  Future<String> translate(String ru, String target) => _translators
      .putIfAbsent(
        target,
        () => OnDeviceTranslator(sourceLanguage: TranslateLanguage.russian, targetLanguage: _lang(target)),
      )
      .translateText(ru);

  @override
  Future<void> ensurePack(String target) async {
    // ML Kit translates through English, so every target needs Russian and English; Indonesian adds its own.
    for (final code in {TranslateLanguage.russian.bcpCode, TranslateLanguage.english.bcpCode, _lang(target).bcpCode}) {
      if (await _models.isModelDownloaded(code)) continue;
      // Setup already asked before using mobile data.
      if (!await _models.downloadModel(code, isWifiRequired: false)) {
        throw StateError('Could not download the $code language pack');
      }
    }
  }

  Future<void> close() async {
    for (final t in _translators.values) {
      await t.close();
    }
    _translators.clear();
  }
}
