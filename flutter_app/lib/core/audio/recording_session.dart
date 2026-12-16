import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../asr/asr_worker.dart';
import '../asr/gigaam_engine.dart';
import '../history/session_store.dart';
import '../models/model_catalog.dart';
import '../models/model_downloader.dart';
import '../translation/translation_service.dart';
import 'audio_format.dart';
import 'audio_recorder_service.dart';
import 'background_session.dart';
import 'chunker_worker.dart';
import 'silero_vad_engine.dart';
import 'vad_chunker.dart';
import 'wav_replay.dart';

class MicrophoneDeniedException implements Exception {
  @override
  String toString() => 'Microphone permission was not granted';
}

/// One recording: microphone → `sessions/<time>/audio.wav` → VAD chunker (in a background
/// isolate) → [chunks] → GigaAM (in another isolate) → [captions].
///
/// If a model is missing, recording still works and the audio is still saved; only chunking or
/// recognition is off ([vadStatus], [asrStatus] say why).
class RecordingSession {
  RecordingSession({AudioRecorderService? recorder, this._background = const BackgroundSession(), this.translation})
    : recorder = recorder ?? AudioRecorderService();

  final AudioRecorderService recorder;
  final BackgroundSession _background;

  /// Translates each final caption into the languages switched on; null for Russian only.
  final TranslationService? translation;

  /// Chunks emitted so far, oldest first.
  final chunks = ValueNotifier<List<AudioChunk>>(const []);

  /// 'Silero VAD v5', or why chunking is off.
  final vadStatus = ValueNotifier<String>('');

  /// Slowest VAD + chunker step so far, in ms, measured in the worker isolate. It no longer
  /// blocks the UI, but it must stay under the buffer length (100 ms) or a queue builds up.
  final slowestFeedMs = ValueNotifier<double>(0);

  /// Final captions so far, in chunk order.
  final captions = ValueNotifier<List<Caption>>(const []);

  /// Text of the speech in progress; empty between sentences.
  final tentative = ValueNotifier<String>('');

  /// Translations of [tentative], when one has finished in time.
  final tentativeTranslations = ValueNotifier<Map<String, String>>(const {});

  /// 'GigaAM v3', or why recognition is off.
  final asrStatus = ValueNotifier<String>('');

  /// Decode time of the latest final caption, in ms.
  final lastDecodeMs = ValueNotifier<double>(0);

  /// Most chunks ever waiting for recognition at once. Above 1-2 means it is falling behind.
  final maxQueueDepth = ValueNotifier<int>(0);

  /// True while a saved recording is being fed through instead of the microphone ([startReplay]).
  final replaying = ValueNotifier<bool>(false);

  /// After a replay: how long chunking and recognition took against the audio's length.
  final replayResult = ValueNotifier<String>('');

  Directory? sessionDir;

  /// Where a recording's captions are written as they arrive; null during a replay.
  CaptionLog? _log;

  /// The recording that just ended, for "saved to History".
  final lastSaved = ValueNotifier<String?>(null);
  ChunkerWorker? _worker;
  AsrWorker? _asr;
  Future<void>? _asrLoading;
  final _waitingForAsr = <AudioChunk>[];
  StreamSubscription<Float32List>? _replay;
  final _translating = <Future<void>>{};
  bool _translatingTentative = false;
  Completer<void>? _replayDone;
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
    await _prepare(files);
    dir.createSync(recursive: true);
    _log = CaptionLog(dir);

    _subs.add(recorder.samples.listen((s) => _worker?.feed(s)));
    await _background.start();
    try {
      await recorder.start(File('${dir.path}/audio.wav'));
    } catch (_) {
      await _teardown();
      rethrow;
    }
  }

  /// Feeds a saved recording through chunking and recognition instead of the microphone, at the pace of the
  /// audio or as fast as possible. [replayResult] reports the speed when it ends. With [saveTo], the captions become
  /// that recording's transcript (replacing any partial one); otherwise nothing is saved.
  Future<void> startReplay(File wav, {bool realTime = true, Directory? saveTo}) async {
    final files = await filesDir();
    sessionDir = null;
    replayResult.value = '';
    await _prepare(files);
    if (saveTo != null) _log = CaptionLog(saveTo, fresh: true);
    await _asrLoading; // measure recognition, not model loading
    await _background.start(); // the same CPU priority as a real recording, locked or not
    replaying.value = true;
    final done = _replayDone = Completer<void>();
    var samples = 0;
    final sw = Stopwatch()..start();
    _replay = wavBuffers(wav, realTime: realTime).listen(
      (b) {
        samples += b.length;
        _worker?.feed(b);
      },
      onError: (Object e) {
        replayResult.value = 'Replay failed: $e';
        if (!done.isCompleted) done.complete();
      },
      onDone: () async {
        await _finishPipeline();
        final audio = samples / kSampleRate;
        final took = sw.elapsedMilliseconds / 1000;
        final ms = [for (final c in captions.value) c.decodeMs]..sort();
        final decode = ms.isEmpty
            ? ''
            : '; decode median ${(ms[ms.length ~/ 2] / 1000).toStringAsFixed(2)} s, worst '
                  '${(ms.last / 1000).toStringAsFixed(2)} s over ${ms.length} chunks; queue max ${maxQueueDepth.value}';
        replayResult.value =
            '${audio.toStringAsFixed(1)} s of audio done in ${took.toStringAsFixed(1)} s '
            '(${realTime ? 'real time, ' : ''}${(took / audio).toStringAsFixed(2)}× its length)$decode';
        // Also in the log, for runs with the screen off.
        debugPrint('Replay: ${replayResult.value}');
        replaying.value = false;
        if (!done.isCompleted) done.complete();
      },
    );
    await done.future;
    await _teardown();
  }

  Future<void> _prepare(Directory files) async {
    chunks.value = const [];
    slowestFeedMs.value = 0;
    captions.value = const [];
    tentative.value = '';
    tentativeTranslations.value = const {};
    lastDecodeMs.value = 0;
    maxQueueDepth.value = 0;
    // GigaAM takes seconds to load: recording starts meanwhile and its first chunks wait.
    _asrLoading = _startAsr(files);
    // Before the audio starts, so the worker receives it from the first buffer.
    await _startWorker(vadModelPath(files));
  }

  Future<void> _startWorker(String modelPath) async {
    try {
      final worker = await ChunkerWorker.spawn(_sileroFactory(modelPath));
      _worker = worker;
      _subs
        ..add(worker.chunks.listen(_addChunk, onError: _onWorkerError))
        ..add(worker.slowestFeedMs.listen((ms) => slowestFeedMs.value = ms))
        ..add(worker.tentativeAudio.listen((a) => _asr?.offerTentative(a)));
      vadStatus.value = 'Silero VAD v5';
    } catch (e) {
      _worker = null;
      vadStatus.value = 'Chunking off: no VAD model at $modelPath';
      debugPrint('RecordingSession: $e');
    }
  }

  Future<void> _startAsr(Directory files) async {
    final packDir = Directory('${files.path}/models/${kGigaTransducerPack.id}');
    if (!ModelDownloader(Directory('${files.path}/models')).isInstalled(kGigaTransducerPack)) {
      asrStatus.value = 'Recognition off: the speech model is not downloaded';
      return;
    }
    asrStatus.value = 'Loading GigaAM v3…';
    try {
      final sw = Stopwatch()..start();
      final asr = await AsrWorker.spawn(_gigaFactory(packDir.path));
      _asr = asr;
      _subs
        ..add(asr.captions.listen(_addCaption, onError: (Object e) => debugPrint('RecordingSession: $e')))
        ..add(asr.tentative.listen(_setTentative))
        ..add(
          asr.queueDepth.listen((n) {
            if (n > maxQueueDepth.value) maxQueueDepth.value = n;
          }),
        );
      asrStatus.value = 'GigaAM v3 (loaded in ${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s)';
      _waitingForAsr.forEach(asr.submit);
      _waitingForAsr.clear();
    } catch (e) {
      asrStatus.value = 'Recognition off: $e';
      debugPrint('RecordingSession: $e');
    }
  }

  void _addChunk(AudioChunk chunk) {
    chunks.value = [...chunks.value, chunk];
    final asr = _asr;
    if (asr != null) {
      asr.submit(chunk);
    } else if (_asrLoading != null) {
      _waitingForAsr.add(chunk);
    }
    // The speech in progress just became this chunk; its final caption follows.
    tentative.value = '';
    tentativeTranslations.value = const {};
  }

  void _addCaption(Caption c) {
    captions.value = [...captions.value, c];
    lastDecodeMs.value = c.decodeMs;
    if (c.text.isNotEmpty) _log?.addCaption(c);
    final tr = translation;
    if (tr == null || c.text.isEmpty) return;
    late final Future<void> job;
    job = tr
        .translateAll(c.text)
        .then((t) {
          if (t.isNotEmpty) {
            _log?.addTranslations(c.index, t);
            captions.value = [for (final x in captions.value) x.index == c.index ? x.withTranslations(t) : x];
          }
        })
        .whenComplete(() => _translating.remove(job));
    _translating.add(job);
  }

  /// Like the Kotlin app: translate the preview too, but never queue more than one, so finals stay first.
  void _setTentative(String text) {
    tentative.value = text;
    final tr = translation;
    if (tr == null || text.isEmpty || _translatingTentative || _translating.isNotEmpty) return;
    _translatingTentative = true;
    tr
        .translateAll(text)
        .then((t) {
          if (tentative.value == text) tentativeTranslations.value = t;
        })
        .whenComplete(() => _translatingTentative = false);
  }

  void _onWorkerError(Object e) {
    // Recording carries on: the WAV is complete without chunks.
    vadStatus.value = 'Chunking stopped: $e';
    _worker = null;
  }

  /// Stops recording, emits the speech still in progress and shuts the worker down.
  /// A replay stops where it is.
  Future<File?> stop() async {
    if (replaying.value) {
      await _replay?.cancel();
      replaying.value = false;
      replayResult.value = 'Replay stopped';
      _replayDone?.complete();
      return null;
    }
    final file = await recorder.stop();
    await _finishPipeline();
    await _teardown();
    final dir = sessionDir;
    if (dir != null) lastSaved.value = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
    return file;
  }

  Future<void> _finishPipeline() async {
    final last = await _worker?.finish() ?? const <AudioChunk>[];
    last.forEach(_addChunk);
    // Captions for every chunk, including those still queued; the stream listener collects them.
    await _asrLoading;
    await _asr?.finish();
    tentative.value = '';
    tentativeTranslations.value = const {};
    // The last captions' translations, so the saved session is complete.
    await Future.wait(List.of(_translating));
    final log = _log;
    _log = null;
    await log?.close();
  }

  Future<void> _teardown() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    _worker?.kill();
    _worker = null;
    _asr?.kill();
    _asr = null;
    _asrLoading = null;
    _waitingForAsr.clear();
    _replay = null;
    _replayDone = null;
    final log = _log;
    _log = null;
    await log?.close();
    await _background.stop();
  }

  Future<void> dispose() async {
    await stop();
    await recorder.dispose();
    chunks.dispose();
    vadStatus.dispose();
    slowestFeedMs.dispose();
    captions.dispose();
    tentative.dispose();
    tentativeTranslations.dispose();
    asrStatus.dispose();
    lastDecodeMs.dispose();
    maxQueueDepth.dispose();
    replaying.dispose();
    replayResult.dispose();
    lastSaved.dispose();
  }
}

/// Top-level so the closure captures only [modelPath]. Made inside a method, it could capture
/// the session, which holds an isolate handle and cannot be sent to another isolate.
VadFactory _sileroFactory(String modelPath) =>
    () => SileroVadEngine.load(modelPath);

/// Top-level for the same reason as [_sileroFactory].
AsrFactory _gigaFactory(String packDir) =>
    () => GigaAmEngine.load(packDir);

String _timestamp(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}${two(t.second)}';
}
