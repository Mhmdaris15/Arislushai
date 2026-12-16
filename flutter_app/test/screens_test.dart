/// Pixel renders of every screen, made on Windows; CI skips them (text rasterises differently on Linux).
@Tags(['golden'])
library;

import 'dart:io';

import 'package:arislushai/core/ai/ai_client.dart';
import 'package:arislushai/core/ai/ai_settings.dart';
import 'package:arislushai/core/asr/asr_engine.dart';
import 'package:arislushai/core/audio/audio_recorder_service.dart';
import 'package:arislushai/core/audio/recording_session.dart';
import 'package:arislushai/core/history/session_store.dart';
import 'package:arislushai/core/live/live_providers.dart';
import 'package:arislushai/core/theme/app_theme.dart';
import 'package:arislushai/core/theme/aura_scaffold.dart';
import 'package:arislushai/core/theme/floating_nav_bar.dart';
import 'package:arislushai/core/theme/theme_mode.dart';
import 'package:arislushai/features/history/history_screen.dart';
import 'package:arislushai/features/history/session_screen.dart';
import 'package:arislushai/features/live/live_screen.dart';
import 'package:arislushai/features/settings/ai_settings_screen.dart';
import 'package:arislushai/features/settings/settings_screen.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Never touches the platform: screens only read the service's notifiers.
class _FakeRecorder implements AudioRecorder {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FixedAi extends AiSettingsNotifier {
  _FixedAi(this.value);
  final AiSettings value;
  @override
  Future<AiSettings> build() async => value;
}

late SharedPreferences _prefs;

Future<void> _loadFont(String family, String path) async {
  final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
  await loader.load();
}

final _today = DateTime.now();
String _id(DateTime t) => '${t.year}${t.month.toString().padLeft(2, '0')}${t.day.toString().padLeft(2, '0')}-140500';

final _sessions = [
  SessionInfo(
    id: _id(_today),
    startedAt: DateTime(_today.year, _today.month, _today.day, 14, 5),
    durationSec: 2834,
    captionCount: 412,
    preview: 'сегодня мы поговорим о романе донны тартт щегол и о том как искусство спасает',
    title: 'Donna Tartt, art and trauma in The Goldfinch',
  ),
  SessionInfo(
    id: _id(_today.subtract(const Duration(days: 1))),
    startedAt: DateTime(_today.year, _today.month, _today.day - 1, 10, 30),
    durationSec: 5120,
    captionCount: 801,
    preview: 'итак начнём с определения производной функции в точке',
  ),
];

final _captions = [
  Caption(
    index: 0,
    startSample: 16000 * 11,
    lengthSamples: 16000 * 4,
    text: 'эта книга кажется очень актуальной и своевременной',
    decodeMs: 300,
    translations: const {'en': 'This book seems very relevant and timely'},
  ),
  Caption(
    index: 1,
    startSample: 16000 * 20,
    lengthSamples: 16000 * 4,
    text: 'искусство порохом и взрывом и также она',
    decodeMs: 300,
    translations: const {'en': 'Art with gunpowder and explosion, and also she'},
  ),
  Caption(
    index: 2,
    startSample: 16000 * 29,
    lengthSamples: 16000 * 4,
    text: 'с вами обсудим что же сподвигло донну тартт написать эту книгу',
    decodeMs: 300,
    translations: const {'en': 'We will discuss what inspired Donna Tartt to write this book'},
  ),
];

Widget _app(
  Widget child, {
  required RecordingSession session,
  AiSettings ai = const AiSettings(),
  List<SessionInfo>? history,
  Brightness brightness = Brightness.light,
}) => ProviderScope(
  overrides: [
    sharedPreferencesProvider.overrideWithValue(_prefs),
    recordingSessionProvider.overrideWithValue(session),
    historyProvider.overrideWith((ref) async => history ?? _sessions),
    sessionDetailProvider.overrideWith(
      (ref, id) async => SessionDetail(
        info: _sessions.first,
        captions: [
          for (final c in _captions)
            SavedCaption(
              index: c.index,
              startMs: c.startSample ~/ 16,
              lengthMs: 4000,
              ru: c.text,
              translations: c.translations,
            ),
        ],
        summary:
            '- Tartt\'s third novel, written over ten years\n- How art helps a person survive trauma\n- '
            'Exam question: compare the painting\'s role with The Secret History',
        summaryCovers: 3,
      ),
    ),
    aiSettingsProvider.overrideWith(() => _FixedAi(ai)),
  ],
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: const MediaQueryData(
        size: Size(390, 844),
        disableAnimations: true,
        padding: EdgeInsets.only(top: 24, bottom: 16),
      ),
      child: AppTheme.standard(
        brightness: brightness,
        child: Navigator(onGenerateRoute: (_) => PageRouteBuilder(pageBuilder: (_, _, _) => child)),
      ),
    ),
  ),
);

Widget _tab(Widget page, int index) => AuraScaffold(
  floatingBar: FloatingNavBar(currentIndex: index, onChanged: (_) {}),
  body: page,
);

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
    await _loadFont('PlusJakartaSans', 'assets/fonts/PlusJakartaSans.ttf');
    await _loadFont('Manrope', 'assets/fonts/Manrope.ttf');
    await _loadFont('JetBrainsMono', 'assets/fonts/JetBrainsMono.ttf');
    await _loadFont('PhosphorRegular', 'assets/fonts/Phosphor-Regular.ttf');
    await _loadFont('PhosphorFill', 'assets/fonts/Phosphor-Fill.ttf');
  });

  late RecordingSession session;
  setUp(() => session = RecordingSession(recorder: AudioRecorderService(recorder: _FakeRecorder())));

  Future<void> shoot(WidgetTester tester, Widget w, String name) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    await tester.runAsync(() async {
      await tester.pumpWidget(w);
      // Providers resolve on real futures; then the illustrations they reveal can be decoded.
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(Navigator).first, matchesGoldenFile('goldens/screen_$name.png'));
  }

  testWidgets('Live, nothing recorded yet', (tester) async {
    await shoot(tester, _app(_tab(LiveScreen(onOpenSession: (_) {}), 0), session: session), 'live_ready');
  });

  testWidgets('Live, after a recording with captions', (tester) async {
    session.captions.value = _captions;
    session.lastSaved.value = _sessions.first.id;
    await shoot(tester, _app(_tab(LiveScreen(onOpenSession: (_) {}), 0), session: session), 'live_captions');
  });

  testWidgets('History', (tester) async {
    await shoot(
      tester,
      _app(
        _tab(HistoryScreen(onOpen: (_) {}, onRecord: () {}), 1),
        session: session,
      ),
      'history',
    );
  });

  testWidgets('History, empty', (tester) async {
    await shoot(
      tester,
      _app(
        _tab(HistoryScreen(onOpen: (_) {}, onRecord: () {}), 1),
        session: session,
        history: const [],
      ),
      'history_empty',
    );
  });

  testWidgets('A saved recording', (tester) async {
    await shoot(
      tester,
      _app(
        SessionScreen(id: _sessions.first.id),
        session: session,
        ai: const AiSettings(keys: {AiProvider.gemini: 'k'}),
      ),
      'session',
    );
  });

  testWidgets('Settings', (tester) async {
    await shoot(tester, _app(_tab(const SettingsScreen(), 2), session: session), 'settings');
  });

  testWidgets('AI summaries, no key yet', (tester) async {
    await shoot(tester, _app(const AiSettingsScreen(), session: session), 'ai_settings');
  });

  testWidgets('AI summaries, dark', (tester) async {
    await shoot(
      tester,
      _app(const AiSettingsScreen(), session: session, brightness: Brightness.dark),
      'ai_settings_dark',
    );
  });

  testWidgets('A saved recording, dark', (tester) async {
    await shoot(
      tester,
      _app(
        SessionScreen(id: _sessions.first.id),
        session: session,
        ai: const AiSettings(keys: {AiProvider.gemini: 'k'}),
        brightness: Brightness.dark,
      ),
      'session_dark',
    );
  });
}
