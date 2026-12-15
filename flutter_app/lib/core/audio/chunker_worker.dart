import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'audio_format.dart';
import 'vad_chunker.dart';

/// Creates the VAD inside the worker isolate. It must be a closure that can be sent to another
/// isolate: capture only plain values such as the model path.
typedef VadFactory = VadEngine Function();

/// Runs the VAD and [VadChunker] in their own isolate, off the UI thread.
///
/// On the UI isolate a VAD step took up to 28.5 ms on a Galaxy A54, over three times the 8 ms a
/// 120 Hz frame allows. Here it can take as long as it needs without the screen stuttering.
/// Buffers arrive and chunks leave in order: Dart ports keep message order between two isolates.
class ChunkerWorker {
  ChunkerWorker._(this._isolate, this._port);

  final Isolate _isolate;
  final ReceivePort _port;
  SendPort? _toWorker;
  final _ready = Completer<void>();
  final _chunks = StreamController<AudioChunk>.broadcast();
  final _slowest = StreamController<double>.broadcast();
  final _tentative = StreamController<Float32List>.broadcast();
  Completer<List<AudioChunk>>? _finished;
  bool _closed = false;

  /// Starts the worker and loads the VAD there. Throws if the VAD cannot be created.
  static Future<ChunkerWorker> spawn(VadFactory createVad, {double maxChunkSeconds = 6}) async {
    final port = ReceivePort();
    final isolate = await Isolate.spawn(
      _workerMain,
      (port.sendPort, createVad, maxChunkSeconds),
      debugName: 'vad-chunker',
      onError: port.sendPort,
    );
    final worker = ChunkerWorker._(isolate, port);
    port.listen(worker._onMessage);
    await worker._ready.future;
    return worker;
  }

  /// Chunks as they are completed, oldest first.
  Stream<AudioChunk> get chunks => _chunks.stream;

  /// The speech in progress (at most the last 12 s), about once per second of audio while someone speaks,
  /// for tentative captions.
  Stream<Float32List> get tentativeAudio => _tentative.stream;

  /// Each time the slowest VAD step so far gets slower, in ms.
  Stream<double> get slowestFeedMs => _slowest.stream;

  /// Queues a buffer of audio. Returns at once; the work happens in the worker.
  void feed(Float32List samples) {
    if (_closed) return;
    _toWorker?.send(_Feed(samples));
  }

  /// Processes everything queued, flushes the VAD and returns the speech still in progress.
  /// The worker shuts down afterwards.
  Future<List<AudioChunk>> finish() {
    final port = _toWorker;
    if (_closed || port == null) return Future.value(const []);
    final done = _finished = Completer<List<AudioChunk>>();
    port.send(const _Finish());
    return done.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        _shutdown();
        return const [];
      },
    );
  }

  /// Stops the worker without waiting for queued audio.
  void kill() => _shutdown();

  void _onMessage(Object? message) {
    switch (message) {
      case SendPort port:
        _toWorker = port;
      case _Ready():
        _ready.complete();
      case _Chunks(:final chunks):
        chunks.forEach(_chunks.add);
      case _Slowest(:final ms):
        _slowest.add(ms);
      case _InProgress(:final audio):
        _tentative.add(audio);
      case _Finished(:final chunks):
        _finished?.complete(chunks);
        _shutdown();
      case _Failed(:final error):
        _fail(error);
      case [final error, _]: // an uncaught error in the worker (onError)
        _fail('$error');
    }
  }

  void _fail(String error) {
    final e = StateError('VAD worker: $error');
    if (!_ready.isCompleted) {
      _ready.completeError(e);
    } else {
      _chunks.addError(e);
    }
    final done = _finished;
    if (done != null && !done.isCompleted) done.complete(const []);
    _shutdown();
  }

  void _shutdown() {
    if (_closed) return;
    _closed = true;
    _port.close();
    _isolate.kill(priority: Isolate.immediate);
    _chunks.close();
    _slowest.close();
    _tentative.close();
  }
}

// Messages. The worker is spawned in the same isolate group, so these objects can be sent as they are.
final class _Feed {
  const _Feed(this.samples);
  final Float32List samples;
}

final class _Finish {
  const _Finish();
}

final class _Ready {
  const _Ready();
}

final class _Chunks {
  const _Chunks(this.chunks);
  final List<AudioChunk> chunks;
}

final class _Slowest {
  const _Slowest(this.ms);
  final double ms;
}

final class _InProgress {
  const _InProgress(this.audio);
  final Float32List audio;
}

final class _Finished {
  const _Finished(this.chunks);
  final List<AudioChunk> chunks;
}

final class _Failed {
  const _Failed(this.error);
  final String error;
}

void _workerMain((SendPort, VadFactory, double) args) {
  final (out, createVad, maxChunkSeconds) = args;
  final inbox = ReceivePort();
  out.send(inbox.sendPort);

  final VadEngine vad;
  try {
    vad = createVad();
  } catch (e) {
    out.send(_Failed('$e'));
    inbox.close();
    return;
  }
  final chunker = VadChunker(vad, maxChunkSeconds: maxChunkSeconds);
  var slowest = 0.0;
  var nextOffer = kSampleRate; // samples fed when the next in-progress offer is due
  out.send(const _Ready());

  inbox.listen((message) {
    switch (message) {
      case _Feed(:final samples):
        final sw = Stopwatch()..start();
        final chunks = chunker.feed(samples);
        final ms = sw.elapsedMicroseconds / 1000;
        if (chunks.isNotEmpty) out.send(_Chunks(chunks));
        if (chunker.fedSamples >= nextOffer) {
          nextOffer = chunker.fedSamples + kSampleRate;
          final now = chunker.inProgressAudio();
          if (now != null) out.send(_InProgress(now));
        }
        if (ms > slowest) {
          slowest = ms;
          out.send(_Slowest(ms));
        }
      case _Finish():
        final tail = chunker.finish();
        vad.dispose();
        inbox.close();
        Isolate.exit(out, _Finished(tail));
    }
  });
}
