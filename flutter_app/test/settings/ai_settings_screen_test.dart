import 'package:arislushai/core/ai/ai_client.dart';
import 'package:arislushai/core/ai/ai_settings.dart';
import 'package:arislushai/core/theme/app_theme.dart';
import 'package:arislushai/core/theme/theme_mode.dart';
import 'package:arislushai/features/settings/ai_settings_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('choosing NVIDIA shows its key page, keeps the Gemini key, and is remembered', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({'gemini_api_key': 'g-key'});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(390, 1400), disableAnimations: true),
            child: AppTheme.standard(
              child: Navigator(
                onGenerateRoute: (_) => PageRouteBuilder(pageBuilder: (_, _, _) => const AiSettingsScreen()),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Gemini key saved'), findsOneWidget);

    await tester.tap(find.text('NVIDIA'));
    await tester.pumpAndSettle();

    expect(find.text('Add your NVIDIA key'), findsOneWidget);
    expect(find.text('Open build.nvidia.com'), findsOneWidget);
    expect(find.text('Gemini, key saved'), findsOneWidget, reason: 'the other key is kept, and the chip says so');
    await tester.scrollUntilVisible(
      find.text(AiProvider.nvidia.defaultModel),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(AiProvider.nvidia.defaultModel), findsOneWidget);
    expect(prefs.getString('ai_provider'), 'nvidia');
  });
}
