import 'dart:async';
import 'dart:io';

import 'package:arislushai/core/ai/ai_client.dart';
import 'package:arislushai/core/ai/ai_settings.dart';
import 'package:arislushai/core/ai/gemini_client.dart';
import 'package:arislushai/core/asr/asr_engine.dart';
import 'package:arislushai/core/history/session_store.dart';
import 'package:arislushai/core/live/live_providers.dart';
import 'package:arislushai/features/summary/live_summary.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _KeySet extends AiSettingsNotifier {
  @override
  Future<AiSettings> build() async => const AiSettings(keys: {AiProvider.gemini: 'k'});
}

/// Each call waits for the test to release it.
class _GatedGemini extends GeminiClient {
  final gates = <Completer<String>>[];
  final users = <String>[];

  @override
  Future<String> generate({
    required String apiKey,
    required String model,
    required String system,
    required String user,
  }) {
    users.add(user);
    final g = Completer<String>();
    gates.add(g);
    return g.future;
  }
}

class _NvidiaChosen extends AiSettingsNotifier {
  @override
  Future<AiSettings> build() async =>
      const AiSettings(provider: AiProvider.nvidia, keys: {AiProvider.gemini: 'g', AiProvider.nvidia: 'nvapi-k'});
}

/// Answers every request with [answer], or fails if it is used at all.
class _Fixed implements AiClient {
  _Fixed([this.answer]);
  final String? answer;
  final keys = <String>[];

  @override
  Future<String> generate({
    required String apiKey,
    required String model,
    required String system,
    required String user,
  }) async {
    if (answer == null) throw StateError('the provider that is not chosen was asked');
    keys.add(apiKey);
    return answer!;
  }

  @override
  Future<List<String>> listModels(String apiKey) async => const [];

  @override
  Future<void> test({required String apiKey, required String model}) async {}
}

class _SpyStore extends SessionStore {
  _SpyStore() : super(Directory('/nowhere'));
  final saved = <int>[];

  @override
  Future<void> saveSummary(
    String id, {
    required String title,
    required String summary,
    required int coveredCaptions,
  }) async => saved.add(coveredCaptions);
}

Caption _c(int i, String text) =>
    Caption(index: i, startSample: i * 16000, lengthSamples: 16000, text: text, decodeMs: 1);

void main() {
  test('stopping while a summary is being written still saves a summary of the whole recording', () async {
    final gemini = _GatedGemini();
    final store = _SpyStore();
    final container = ProviderContainer(
      overrides: [
        aiSettingsProvider.overrideWith(_KeySet.new),
        geminiClientProvider.overrideWithValue(gemini),
        sessionStoreProvider.overrideWith((ref) async => store),
      ],
    );
    addTearDown(container.dispose);
    final n = container.read(liveSummaryProvider.notifier);

    final manual = n.summarizeNow([_c(0, 'первая фраза')]);
    await pumpEventQueue();
    expect(gemini.users, hasLength(1));

    final finish = n.finishRecording('20261216-140500', [_c(0, 'первая фраза'), _c(1, 'вторая фраза')]);
    gemini.gates[0].complete('TITLE: Лекция\nSUMMARY:\n- first');
    await manual;
    await pumpEventQueue();

    expect(gemini.users, hasLength(2), reason: 'the stop brings the summary up to date');
    expect(gemini.users[1], contains('вторая фраза'));
    expect(gemini.users[1], isNot(contains('первая фраза')), reason: 'only what the summary does not cover yet');
    gemini.gates[1].complete('TITLE: Лекция\nSUMMARY:\n- first\n- second');
    await finish;

    expect(store.saved, [2]);
  });

  test('summaries go to the chosen provider, with that provider\'s key', () async {
    final nvidia = _Fixed('TITLE: Клетки\nSUMMARY:\n- mitochondria');
    final container = ProviderContainer(
      overrides: [
        aiSettingsProvider.overrideWith(_NvidiaChosen.new),
        geminiClientProvider.overrideWithValue(_Fixed()),
        nvidiaClientProvider.overrideWithValue(nvidia),
      ],
    );
    addTearDown(container.dispose);

    await container.read(liveSummaryProvider.notifier).summarizeNow([_c(0, 'митохондрии')]);

    final state = container.read(liveSummaryProvider);
    expect(state.error, isEmpty);
    expect(state.title, 'Клетки');
    expect(nvidia.keys, ['nvapi-k']);
  });
}
