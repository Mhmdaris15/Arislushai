import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'audio_recorder_service.dart';
import 'background_session.dart';
import 'chunker_worker.dart';
import 'silero_vad_engine.dart';
import 'vad_chunker.dart';

class MicrophoneDeniedException implements Exception {
  @override
  String toString() => 'Microphone permission was not granted';
}

/// One recording: microphone → `sessions/<time>/audio.wav` → VAD chunker (in a background
/// isolate) → [chunks].
///
/// If the VAD model is missing, recording still works and the audio is still saved;
/// only chunking is off ([vadStatus] says why).
class RecordingSession {
  RecordingSession({AudioRecorderService? recorder, this._background = const BackgroundSession()})
    : recorder = recorder ?? AudioRecorderService();

  final AudioRecorderService recorder;
  final BackgroundSession _background;

  /// Chunks emitted so far, oldest first.
  final chunks = ValueNotifier<List<AudioChunk>>(const []);

  /// 'Silero VAD v5', or why chunking is off.
  final vadStatus = ValueNotifier<String>('');

  /// Slowest VAD + chunker step so far, in ms, measured in the worker isolate. It no longer
  /// blocks the UI, but it must stay under the buffer length (100 ms) or a queue builds up.
  final slowestFeedMs = ValueNotifier<double>(0);

  Directory? sessionDir;
  ChunkerWorker? _worker;
  final _subs = <StreamSubscription<Object?>>[];

  /// Where the app keeps sessions and models. On Android this is
  /// `/sdcard/Android/data/<package>/files`, reachable with `adb pull` and `scripts/push-models.ps1`.
  static Future<Directory> filesDir() async =>
      await getExternalStorageDirectory() ?? await getApplicationSupportDirectory();

  static String vadModelPath(Directory files) => '${files.path}/models/vad/silero_vad_v5.onnx';

  Future<void> start() async {
    if (!await recorder.ensurePermission()) throw MicrophoneDeniedException();

    final files = await filesDir();
    final dir = Directory('${files.path}/sessions/${_timestamp(DateTime.now())}');
    sessionDir = dir;
    chunks.value = const [];
    slowestFeedMs.value = 0;
    // Before the recorder starts, so the worker receives the audio from its first buffer.
    await _startWorker(vadModelPath(files));

    _subs.add(recorder.samples.listen((s) => _worker?.feed(s)));
    await _background.start();
    try {
      await recorder.start(File('${dir.path}/audio.wav'));
    } catch (_) {
      await _teardown();
      rethrow;
    }
  }

  Future<void> _startWorker(String modelPath) async {
    try {
      final worker = await ChunkerWorker.spawn(_sileroFactory(modelPath));
      _worker = worker;
      _subs
        ..add(worker.chunks.listen(_addChunk, onError: _onWorkerError))
        ..add(worker.slowestFeedMs.listen((ms) => slowestFeedMs.value = ms));
      vadStatus.value = 'Silero VAD v5';
    } catch (e) {
      _worker = null;
      vadStatus.value = 'Chunking off: no VAD model at $modelPath';
      debugPrint('RecordingSession: $e');
    }
  }

  void _addChunk(AudioChunk chunk) => chunks.value = [...chunks.value, chunk];

  void _onWorkerError(Object e) {
    // Recording carries on: the WAV is complete without chunks.
    vadStatus.value = 'Chunking stopped: $e';
    _worker = null;
  }

  /// Stops recording, emits the speech still in progress and shuts the worker down.
  Future<File?> stop() async {
    final file = await recorder.stop();
    final last = await _worker?.finish() ?? const <AudioChunk>[];
    if (last.isNotEmpty) chunks.value = [...chunks.value, ...last];
    await _teardown();
    return file;
  }

  Future<void> _teardown() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    _worker?.kill();
    _worker = null;
    await _background.stop();
  }

  Future<void> dispose() async {
    await stop();
    await recorder.dispose();
    chunks.dispose();
    vadStatus.dispose();
    slowestFeedMs.dispose();
  }
}

/// Top-level so the closure captures only [modelPath]. Made inside a method, it could capture
/// the session, which holds an isolate handle and cannot be sent to another isolate.
VadFactory _sileroFactory(String modelPath) => () => SileroVadEngine.load(modelPath);

String _timestamp(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}${two(t.second)}';
}
