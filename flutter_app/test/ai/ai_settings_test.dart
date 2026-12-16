import 'package:arislushai/core/ai/ai_client.dart';
import 'package:arislushai/core/ai/ai_settings.dart';
import 'package:arislushai/core/theme/theme_mode.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> start() async {
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('each provider keeps its own key and model, so switching loses neither', () async {
    // What 2.0.0 saved: a Gemini key and model.
    SharedPreferences.setMockInitialValues({'ai_model': 'gemini-3.1-pro'});
    FlutterSecureStorage.setMockInitialValues({'gemini_api_key': 'g-key'});
    final c = await start();
    var ai = await c.read(aiSettingsProvider.future);
    expect(ai.provider, AiProvider.gemini);
    expect((ai.apiKey, ai.model), ('g-key', 'gemini-3.1-pro'));

    final n = c.read(aiSettingsProvider.notifier);
    await n.setProvider(AiProvider.nvidia);
    ai = c.read(aiSettingsProvider).value!;
    expect(ai.ready, isFalse, reason: 'no NVIDIA key yet');
    expect(ai.model, AiProvider.nvidia.defaultModel);

    await n.setApiKey('nvapi-x');
    await n.setModel('z-ai/glm-5.3-flash');
    expect(c.read(aiSettingsProvider).value!.ready, isTrue);

    await n.setProvider(AiProvider.gemini);
    ai = c.read(aiSettingsProvider).value!;
    expect((ai.apiKey, ai.model), ('g-key', 'gemini-3.1-pro'));

    final again = await (await start()).read(aiSettingsProvider.future);
    expect(again.provider, AiProvider.gemini);
    expect(again.keyFor(AiProvider.nvidia), 'nvapi-x');
    expect(again.modelFor(AiProvider.nvidia), 'z-ai/glm-5.3-flash');
  });
}
