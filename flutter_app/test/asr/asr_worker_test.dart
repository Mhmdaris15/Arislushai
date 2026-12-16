import 'dart:io' show sleep;
import 'dart:typed_data';

import 'package:arislushai/core/asr/asr_worker.dart';
import 'package:arislushai/core/audio/vad_chunker.dart';
import 'package:flutter_test/flutter_test.dart';

/// Names what it was given (`n=<samples>`) after blocking for [delayMs], like a real decode would.
class FakeAsr implements AsrEngine {
  FakeAsr(this.delayMs);
  final int delayMs;

  @override
  String transcribe(Float32List samples) {
    sleep(Duration(milliseconds: delayMs));
    return 'n=${samples.length}';
  }

  @override
  void dispose() {}
}

AsrFactory fake(int delayMs) =>
    () => FakeAsr(delayMs);

AsrEngine broken() => throw StateError('model missing');

AudioChunk chunk(int index, int length) =>
    AudioChunk(index: index, startSample: index * 16000, samples: Float32List(length), end: ChunkEnd.pause);

void main() {
  test('captions arrive in submit order', () async {
    final w = await AsrWorker.spawn(fake(20));
    final got = <Caption>[];
    w.captions.listen(got.add);
    for (var i = 0; i < 4; i++) {
      w.submit(chunk(i, 100 + i));
    }
    final all = await w.finish();

    expect(all.map((c) => c.index), [0, 1, 2, 3]);
    expect(all.map((c) => c.text), ['n=100', 'n=101', 'n=102', 'n=103']);
    expect(got.map((c) => c.index), [0, 1, 2, 3]);
    expect(all.first.startSample, 0);
    expect(all.first.lengthSamples, 100);
    expect(all.first.decodeMs, greaterThanOrEqualTo(15));
  });

  test('final chunks beat tentative audio', () async {
    final w = await AsrWorker.spawn(fake(150));
    final tentative = <String>[];
    w.tentative.listen(tentative.add);
    w.submit(chunk(0, 100));
    w.offerTentative(Float32List(7)); // speech in progress after chunk 0...
    w.submit(chunk(1, 200)); // ...which then became chunk 1: the tentative is stale
    final all = await w.finish();

    expect(all.map((c) => c.text), ['n=100', 'n=200']);
    expect(tentative, isNot(contains('n=7')));
  });

  test('only latest tentative is decoded', () async {
    final w = await AsrWorker.spawn(fake(200));
    final tentative = <String>[];
    w.tentative.listen(tentative.add);
    w.submit(chunk(0, 100)); // keeps the worker busy while three tentatives arrive
    w.offerTentative(Float32List(5));
    w.offerTentative(Float32List(6));
    w.offerTentative(Float32List(7));
    await Future<void>.delayed(const Duration(milliseconds: 900));
    await w.finish();

    expect(tentative, ['n=7']);
  });

  test('finish waits for queued chunks', () async {
    final w = await AsrWorker.spawn(fake(100));
    for (var i = 0; i < 5; i++) {
      w.submit(chunk(i, 10));
    }
    final all = await w.finish();

    expect(all, hasLength(5));
  });

  test('queue depth reports waiting chunks', () async {
    final w = await AsrWorker.spawn(fake(100));
    final depths = <int>[];
    w.queueDepth.listen(depths.add);
    for (var i = 0; i < 3; i++) {
      w.submit(chunk(i, 10));
    }
    await w.finish();

    expect(depths, isNotEmpty);
    expect(depths.reduce((a, b) => a > b ? a : b), greaterThanOrEqualTo(2));
    expect(depths.last, 0);
  });

  test('spawn fails when engine cannot load', () async {
    await expectLater(AsrWorker.spawn(broken), throwsA(isA<StateError>()));
  });
}
