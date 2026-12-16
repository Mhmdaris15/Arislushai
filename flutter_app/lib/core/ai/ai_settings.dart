import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../account/account.dart';
import '../theme/theme_mode.dart' show sharedPreferencesProvider;
import 'ai_client.dart';
import 'gemini_client.dart';
import 'nvidia_client.dart';

class AiSettings {
  const AiSettings({
    this.provider = AiProvider.gemini,
    this.keys = const {},
    this.models = const {},
    this.language = 'English',
    this.autoSummary = true,
    this.signedIn = false,
  });

  /// Who writes summaries now.
  final AiProvider provider;

  /// Each provider's key and chosen model, kept when switching. A missing model means the provider's default.
  final Map<AiProvider, String> keys;
  final Map<AiProvider, String> models;

  /// The language summaries are written in.
  final String language;

  /// Summarize and title each recording when it stops.
  final bool autoSummary;

  /// Whether a Google account is signed in; the server provider needs one instead of a key.
  final bool signedIn;

  String keyFor(AiProvider p) => keys[p] ?? '';
  String modelFor(AiProvider p) => models[p] ?? p.defaultModel;

  String get apiKey => keyFor(provider);
  String get model => modelFor(provider);

  bool get ready => provider.needsKey ? apiKey.isNotEmpty && model.isNotEmpty : signedIn;

  AiSettings copyWith({
    AiProvider? provider,
    Map<AiProvider, String>? keys,
    Map<AiProvider, String>? models,
    String? language,
    bool? autoSummary,
    bool? signedIn,
  }) => AiSettings(
    provider: provider ?? this.provider,
    keys: keys ?? this.keys,
    models: models ?? this.models,
    language: language ?? this.language,
    autoSummary: autoSummary ?? this.autoSummary,
    signedIn: signedIn ?? this.signedIn,
  );
}

final geminiClientProvider = Provider<AiClient>((ref) => GeminiClient());
final nvidiaClientProvider = Provider<AiClient>((ref) => NvidiaClient());

/// The client for [p], for `ref.read` in providers and widgets alike; tests override the providers above.
Provider<AiClient> aiClientOf(AiProvider p) => switch (p) {
  AiProvider.gemini => geminiClientProvider,
  AiProvider.nvidia => nvidiaClientProvider,
  AiProvider.server => serverClientProvider,
};

/// Keys live in Android's encrypted storage; the other choices in ordinary preferences. Gemini keeps the names 2.0.0
/// used, so an update keeps its key and model.
final aiSettingsProvider = AsyncNotifierProvider<AiSettingsNotifier, AiSettings>(AiSettingsNotifier.new);

class AiSettingsNotifier extends AsyncNotifier<AiSettings> {
  static const _secure = FlutterSecureStorage();

  static String _keyName(AiProvider p) => '${p.name}_api_key';
  static String _modelPref(AiProvider p) => p == AiProvider.gemini ? 'ai_model' : 'ai_model_${p.name}';

  @override
  Future<AiSettings> build() async {
    final signedIn = ref.watch(accountProvider).value != null;
    final p = ref.read(sharedPreferencesProvider);
    final keys = <AiProvider, String>{};
    final models = <AiProvider, String>{};
    for (final provider in AiProvider.values.where((p) => p.needsKey)) {
      final k = await _secure.read(key: _keyName(provider));
      if (k != null && k.isNotEmpty) keys[provider] = k;
      final m = p.getString(_modelPref(provider));
      if (m != null && m.isNotEmpty) models[provider] = m;
    }
    return AiSettings(
      provider: AiProvider.values.asNameMap()[p.getString('ai_provider')] ?? AiProvider.gemini,
      keys: keys,
      models: models,
      language: p.getString('ai_language') ?? 'English',
      autoSummary: p.getBool('ai_auto_summary') ?? true,
      signedIn: signedIn,
    );
  }

  AiSettings get _now => state.value ?? const AiSettings();

  Future<void> setProvider(AiProvider provider) async {
    await ref.read(sharedPreferencesProvider).setString('ai_provider', provider.name);
    state = AsyncData(_now.copyWith(provider: provider));
  }

  /// Sets or, when empty, removes the current provider's key.
  Future<void> setApiKey(String key) async {
    final k = key.trim();
    final p = _now.provider;
    if (k.isEmpty) {
      await _secure.delete(key: _keyName(p));
    } else {
      await _secure.write(key: _keyName(p), value: k);
    }
    state = AsyncData(_now.copyWith(keys: {..._now.keys, p: k}..removeWhere((_, v) => v.isEmpty)));
  }

  /// Sets the current provider's model.
  Future<void> setModel(String model) async {
    final p = _now.provider;
    await ref.read(sharedPreferencesProvider).setString(_modelPref(p), model);
    state = AsyncData(_now.copyWith(models: {..._now.models, p: model}));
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
