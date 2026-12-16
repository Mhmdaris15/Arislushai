import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/recording_session.dart';
import '../history/session_store.dart';
import '../settings/translation_targets.dart';

/// The one recording session of the app. It outlives tab switches, so a lecture keeps recording while you look at
/// History or Settings.
final recordingSessionProvider = Provider<RecordingSession>((ref) {
  final s = RecordingSession(translation: ref.read(translationServiceProvider));
  ref.onDispose(() => unawaited(s.dispose()));
  return s;
});

final sessionStoreProvider = FutureProvider<SessionStore>(
  (ref) async => SessionStore(Directory('${(await RecordingSession.filesDir()).path}/sessions')),
);

/// Saved recordings, newest first. Invalidate after recording, summarizing or deleting.
final historyProvider = FutureProvider<List<SessionInfo>>(
  (ref) async => (await ref.watch(sessionStoreProvider.future)).list(),
);

final sessionDetailProvider = FutureProvider.family<SessionDetail, String>(
  (ref, id) async => (await ref.watch(sessionStoreProvider.future)).load(id),
);
