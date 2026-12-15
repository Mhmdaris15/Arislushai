import 'package:arislushai/core/translation/translation_service.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeTranslator implements Translator {
  final failing = <String>{};
  final calls = <String>[];
  final ensured = <String>[];

  @override
  Future<String> translate(String ru, String target) async {
    calls.add(target);
    if (failing.contains(target)) throw StateError('no $target pack');
    return '$target:$ru';
  }

  @override
  Future<void> ensurePack(String target) async => ensured.add(target);
}

void main() {
  test('translates only enabled targets', () async {
    final t = FakeTranslator();
    final s = TranslationService(t, () => {'en'});

    expect(await s.translateAll('привет'), {'en': 'en:привет'});
    expect(t.calls, ['en']);
  });

  test('both targets when both are on', () async {
    final s = TranslationService(FakeTranslator(), () => {'en', 'id'});

    expect(await s.translateAll('да'), {'en': 'en:да', 'id': 'id:да'});
  });

  test('none enabled returns empty map', () async {
    final t = FakeTranslator();
    final s = TranslationService(t, () => {});

    expect(await s.translateAll('привет'), isEmpty);
    expect(t.calls, isEmpty);
  });

  test('empty text is not translated', () async {
    final t = FakeTranslator();
    final s = TranslationService(t, () => {'en'});

    expect(await s.translateAll('  '), isEmpty);
    expect(t.calls, isEmpty);
  });

  test('one failing language does not drop the other', () async {
    final t = FakeTranslator()..failing.add('en');
    final s = TranslationService(t, () => {'en', 'id'});

    expect(await s.translateAll('да'), {'id': 'id:да'});
  });

  test('a switch change applies to the next caption', () async {
    var targets = {'en'};
    final s = TranslationService(FakeTranslator(), () => targets);
    await s.translateAll('a');
    targets = {'id'};

    expect(await s.translateAll('b'), {'id': 'id:b'});
  });

  test('ensurePacks downloads only enabled targets', () async {
    final t = FakeTranslator();
    await TranslationService(t, () => {'id'}).ensurePacks();

    expect(t.ensured, ['id']);
  });
}
