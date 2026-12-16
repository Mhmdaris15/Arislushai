import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../theme/theme_mode.dart' show sharedPreferencesProvider;
import 'gemini_client.dart';

class AiSettings {
  const AiSettings({this.apiKey = '', this.model = kDefaultGeminiModel, this.language = 'English', this.autoSummary = true});

  final String apiKey;
  final String model;

  /// The language summaries are written in.
  final String language;

  /// Summarize and title each recording when it stops.
  final bool autoSummary;

  bool get ready => apiKey.isNotEmpty && model.isNotEmpty;

  AiSettings copyWith({String? apiKey, String? model, String? language, bool? autoSummary}) => AiSettings(
    apiKey: apiKey ?? this.apiKey,
    model: model ?? this.model,
    language: language ?? this.language,
    autoSummary: autoSummary ?? this.autoSummary,
  );
}

final geminiClientProvider = Provider<GeminiClient>((ref) => GeminiClient());

/// The Gemini key lives in Android's encrypted storage; the other choices in ordinary preferences.
final aiSettingsProvider = AsyncNotifierProvider<AiSettingsNotifier, AiSettings>(AiSettingsNotifier.new);

class AiSettingsNotifier extends AsyncNotifier<AiSettings> {
  static const _secure = FlutterSecureStorage();
  static const _keyName = 'gemini_api_key';

  @override
  Future<AiSettings> build() async {
    final p = ref.read(sharedPreferencesProvider);
    final key = await _secure.read(key: _keyName) ?? '';
    return AiSettings(
      apiKey: key,
      model: p.getString('ai_model') ?? kDefaultGeminiModel,
      language: p.getString('ai_language') ?? 'English',
      autoSummary: p.getBool('ai_auto_summary') ?? true,
    );
  }

  AiSettings get _now => state.value ?? const AiSettings();

  Future<void> setApiKey(String key) async {
    final k = key.trim();
    if (k.isEmpty) {
      await _secure.delete(key: _keyName);
    } else {
      await _secure.write(key: _keyName, value: k);
    }
    state = AsyncData(_now.copyWith(apiKey: k));
  }

  Future<void> setModel(String model) async {
    await ref.read(sharedPreferencesProvider).setString('ai_model', model);
    state = AsyncData(_now.copyWith(model: model));
  }

  Future<void> setLanguage(String language) async {
    await ref.read(sharedPreferencesProvider).setString('ai_language', language);
    state = AsyncData(_now.copyWith(language: language));
  }

  Future<void> setAutoSummary(bool on) async {
    await ref.read(sharedPreferencesProvider).setBool('ai_auto_summary', on);
    state = AsyncData(_now.copyWith(autoSummary: on));
  }
}
