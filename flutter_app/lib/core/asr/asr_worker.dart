import 'dart:async';
import 'dart:collection';
import 'dart:isolate';
import 'dart:typed_data';

import '../audio/vad_chunker.dart';
import 'asr_engine.dart';

export 'asr_engine.dart';

/// Runs speech recognition in its own isolate, like the Kotlin app's `Pipeline.kt`:
///
/// - finished chunks ([submit]) are decoded first, in order;
/// - when none are waiting, the newest in-progress audio ([offerTentative]) is decoded as a tentative caption,
///   and older offers are dropped;
/// - a tentative whose speech has since become a finished chunk is never shown.
///
/// Each tentative offer carries how many chunks had been submitted at the time. When that count has moved on,
/// the offer is stale, so both sides check it: the worker before decoding, this side before showing the text.
class AsrWorker {
  AsrWorker._(this._isolate, this._port);

  final Isolate _isolate;
  final ReceivePort _port;
  SendPort? _toWorker;
  final _ready = Completer<void>();
  final _captions = StreamController<Caption>.broadcast();
  final _tentative = StreamController<String>.broadcast();
  final _depth = StreamController<int>.broadcast();
  final _all = <Caption>[];
  Completer<List<Caption>>? _finished;
  int _submitted = 0;
  bool _closed = false;

  /// Starts the worker and loads the engine there (a few seconds for GigaAM). Throws if it cannot load.
  static Future<AsrWorker> spawn(AsrFactory createEngine) async {
    final port = ReceivePort();
    final isolate = await Isolate.spawn(
      _workerMain,
      (port.sendPort, createEngine),
      debugName: 'asr',
      onError: port.sendPort,
    );
    final worker = AsrWorker._(isolate, port);
    port.listen(worker._onMessage);
    await worker._ready.future;
    return worker;
  }

  /// Final captions, in chunk order. A chunk that failed to decode arrives as an error; later ones still come.
  Stream<Caption> get captions => _captions.stream;

  /// Text of the speech in progress. Replaced by a final caption once its chunk ends.
  Stream<String> get tentative => _tentative.stream;

  /// Chunks waiting to be decoded, each time it changes.
  Stream<int> get queueDepth => _depth.stream;

  void submit(AudioChunk chunk) {
    if (_closed) return;
    _submitted++;
    _toWorker?.send(_Final(chunk));
  }

  /// The speech in progress so far. Cheap to call often: only the newest offer is decoded.
  void offerTentative(Float32List audio) {
    if (_closed) return;
    _toWorker?.send(_Tentative(audio, _submitted));
  }

  /// Decodes every chunk still queued (tentatives are skipped), then shuts the worker down.
  /// Returns all captions of this worker's life, in order.
  Future<List<Caption>> finish({Duration timeout = const Duration(minutes: 2)}) {
    final port = _toWorker;
    if (_closed || port == null) return Future.value(List.of(_all));
    final done = _finished = Completer<List<Caption>>();
    port.send(const _Finish());
    return done.future.timeout(
      timeout,
      onTimeout: () {
        _shutdown();
        return List.of(_all);
      },
    );
  }

  /// Stops at once, dropping queued chunks.
  void kill() => _shutdown();

  void _onMessage(Object? message) {
    switch (message) {
      case SendPort port:
        _toWorker = port;
      case _Ready():
        _ready.complete();
      case _CaptionMsg(:final caption):
        _all.add(caption);
        _captions.add(caption);
      case _DecodeFailed(:final index, :final error):
        _captions.addError(StateError('Chunk $index: $error'));
      case _TentativeText(:final text, :final seq):
        if (seq == _submitted) _tentative.add(text);
      case _Depth(:final n):
        _depth.add(n);
      case _Finished():
        _finished?.complete(List.of(_all));
        _shutdown();
      case _Failed(:final error):
        _fail(error);
      case [final error, _]: // an uncaught error in the worker (onError)
        _fail('$error');
    }
  }

  void _fail(String error) {
    final e = StateError('Recognition worker: $error');
    if (!_ready.isCompleted) {
      _ready.completeError(e);
    } else {
      _captions.addError(e);
    }
    final done = _finished;
    if (done != null && !done.isCompleted) done.complete(List.of(_all));
    _shutdown();
  }

  void _shutdown() {
    if (_closed) return;
    _closed = true;
    _port.close();
    _isolate.kill(priority: Isolate.immediate);
    _captions.close();
    _tentative.close();
    _depth.close();
  }
}

// Messages. The worker is spawned in the same isolate group, so these objects can be sent as they are.
final class _Final {
  const _Final(this.chunk);
  final AudioChunk chunk;
}

final class _Tentative {
  const _Tentative(this.audio, this.seq);
  final Float32List audio;
  final int seq;
}

final class _Finish {
  const _Finish();
}

final class _Ready {
  const _Ready();
}

final class _CaptionMsg {
  const _CaptionMsg(this.caption);
  final Caption caption;
}

final class _DecodeFailed {
  const _DecodeFailed(this.index, this.error);
  final int index;
  final String error;
}

final class _TentativeText {
  const _TentativeText(this.text, this.seq);
  final String text;
  final int seq;
}

final class _Depth {
  const _Depth(this.n);
  final int n;
}

final class _Finished {
  const _Finished();
}

final class _Failed {
  const _Failed(this.error);
  final String error;
}

void _workerMain((SendPort, AsrFactory) args) {
  final (out, createEngine) = args;
  final inbox = ReceivePort();
  out.send(inbox.sendPort);

  final AsrEngine engine;
  try {
    engine = createEngine();
  } catch (e) {
    out.send(_Failed('$e'));
    inbox.close();
    return;
  }
  out.send(const _Ready());

  final finals = Queue<AudioChunk>();
  _Tentative? latest;
  var finalsSeen = 0;
  var finishing = false;
  var scheduled = false;

  void step() {
    scheduled = false;
    if (finals.isNotEmpty) {
      final c = finals.removeFirst();
      final sw = Stopwatch()..start();
      try {
        final text = engine.transcribe(c.samples);
        out.send(
          _CaptionMsg(
            Caption(
              index: c.index,
              startSample: c.startSample,
              lengthSamples: c.samples.length,
              text: text,
              decodeMs: sw.elapsedMicroseconds / 1000,
            ),
          ),
        );
      } catch (e) {
        out.send(_DecodeFailed(c.index, '$e'));
      }
      out.send(_Depth(finals.length));
    } else if (finishing) {
      engine.dispose();
      inbox.close();
      Isolate.exit(out, const _Finished());
    } else if (latest != null) {
      final t = latest!;
      latest = null;
      if (t.seq == finalsSeen) {
        try {
          out.send(_TentativeText(engine.transcribe(t.audio), t.seq));
        } catch (_) {
          // A tentative caption is a preview; the final caption reports errors.
        }
      }
    } else {
      return; // idle until the next message
    }
    // Messages that arrived during the decode are queued ahead of this zero timer, so they are read first.
    scheduled = true;
    Timer.run(step);
  }

  void schedule() {
    if (scheduled) return;
    scheduled = true;
    Timer.run(step);
  }

  inbox.listen((message) {
    switch (message) {
      case _Final(:final chunk):
        finalsSeen++;
        finals.add(chunk);
        out.send(_Depth(finals.length));
      case final _Tentative t:
        latest = t;
      case _Finish():
        finishing = true;
        latest = null;
    }
    schedule();
  });
}
