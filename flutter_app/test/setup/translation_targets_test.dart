import 'package:arislushai/core/settings/translation_targets.dart';
import 'package:arislushai/core/theme/theme_mode.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> fresh() async {
  final prefs = await SharedPreferences.getInstance();
  return ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
}

void main() {
  test('a new install translates into English only', () async {
    SharedPreferences.setMockInitialValues({});
    final c = await fresh();
    expect(c.read(translationTargetsProvider), {'en'});
    c.dispose();
  });

  test('switching languages survives a restart, including switching all off', () async {
    SharedPreferences.setMockInitialValues({});
    var c = await fresh();
    await c.read(translationTargetsProvider.notifier).set('id', on: true);
    await c.read(translationTargetsProvider.notifier).set('en', on: false);
    expect(c.read(translationTargetsProvider), {'id'});
    await c.read(translationTargetsProvider.notifier).set('id', on: false);
    c.dispose();

    c = await fresh();
    expect(c.read(translationTargetsProvider), isEmpty);
    c.dispose();
  });

  test('unknown language codes are refused', () async {
    SharedPreferences.setMockInitialValues({});
    final c = await fresh();
    expect(() => c.read(translationTargetsProvider.notifier).set('de', on: true), throwsArgumentError);
    c.dispose();
  });
}
