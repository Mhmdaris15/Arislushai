import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/theme_mode.dart' show sharedPreferencesProvider;
import '../translation/translation_service.dart';

/// Languages captions can be translated into, Russian → target. ML Kit pivots Indonesian through English itself.
const kTranslationLanguages = {'en': 'English', 'id': 'Indonesian'};

/// Which translations are on. Each can be switched off on its own, or all of them (Russian only).
/// The Kotlin app always translated into both; switching a language off here skips its translation and its
/// ~30 MB language pack. A new install starts with English only.
final translationTargetsProvider = NotifierProvider<TranslationTargetsNotifier, Set<String>>(
  TranslationTargetsNotifier.new,
);

/// One translator for the app; it reads the switches for every caption.
final translationServiceProvider = Provider<TranslationService>(
  (ref) => TranslationService(MlKitTranslator(), () => ref.read(translationTargetsProvider)),
);

class TranslationTargetsNotifier extends Notifier<Set<String>> {
  static const _key = 'translation_targets';

  @override
  Set<String> build() {
    final saved = ref.watch(sharedPreferencesProvider).getStringList(_key);
    if (saved == null) return const {'en'};
    return {
      for (final c in saved)
        if (kTranslationLanguages.containsKey(c)) c,
    };
  }

  Future<void> set(String code, {required bool on}) async {
    if (!kTranslationLanguages.containsKey(code)) throw ArgumentError.value(code, 'code', 'not a translation language');
    state = on ? {...state, code} : ({...state}..remove(code));
    await ref.read(sharedPreferencesProvider).setStringList(_key, state.toList()..sort());
  }
}
