import 'dart:io';

import 'package:arislushai/core/ai/ai_settings.dart';
import 'package:arislushai/core/audio/audio_recorder_service.dart';
import 'package:arislushai/core/audio/recording_session.dart';
import 'package:arislushai/core/history/session_store.dart';
import 'package:arislushai/core/live/live_providers.dart';
import 'package:arislushai/core/theme/app_theme.dart';
import 'package:arislushai/core/theme/theme_mode.dart';
import 'package:arislushai/features/history/session_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRecorder implements AudioRecorder {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _NoKey extends AiSettingsNotifier {
  @override
  Future<AiSettings> build() async => const AiSettings();
}

const _id = '20261216-140500';

void main() {
  testWidgets('the recording in progress cannot be deleted from its page', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final session = RecordingSession(recorder: AudioRecorderService(recorder: _FakeRecorder()))
      ..sessionDir = Directory('/files/sessions/$_id');
    var deleted = false;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          recordingSessionProvider.overrideWithValue(session),
          aiSettingsProvider.overrideWith(_NoKey.new),
          sessionDetailProvider.overrideWith(
            (ref, id) async => SessionDetail(
              info: SessionInfo(
                id: _id,
                startedAt: DateTime(2026, 12, 16, 14, 5),
                durationSec: 60,
                captionCount: 1,
                preview: 'привет',
              ),
              captions: const [SavedCaption(index: 0, startMs: 0, lengthMs: 1000, ru: 'привет', translations: {})],
            ),
          ),
          sessionStoreProvider.overrideWith((ref) async => _SpyStore(() => deleted = true)),
        ],
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(390, 844), disableAnimations: true),
            child: AppTheme.standard(
              brightness: Brightness.light,
              child: Navigator(
                onGenerateRoute: (_) => PageRouteBuilder(pageBuilder: (_, _, _) => const SessionScreen(id: _id)),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Delete'));
    await tester.pump();

    expect(find.text('Delete this recording?'), findsNothing);
    expect(find.text('Stop the recording before deleting it.'), findsOneWidget);
    expect(deleted, isFalse);
    await tester.pump(const Duration(seconds: 3)); // let the toast leave
  });
}

class _SpyStore extends SessionStore {
  _SpyStore(this.onDelete) : super(Directory('/nowhere'));
  final void Function() onDelete;

  @override
  Future<void> delete(String id) async => onDelete();
}
