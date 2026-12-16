import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:arislushai/core/asr/asr_engine.dart';
import 'package:arislushai/core/history/session_store.dart';
import 'package:flutter_test/flutter_test.dart';

Caption cap(int i, String text, {int startSec = 0}) =>
    Caption(index: i, startSample: startSec * 16000, lengthSamples: 16000 * 3, text: text, decodeMs: 300);

/// A 16 kHz mono PCM16 WAV of [seconds]: only its size matters to the store.
void writeWav(File f, double seconds) {
  f.parent.createSync(recursive: true);
  f.writeAsBytesSync(Uint8List(44 + (seconds * 32000).round()));
}

void main() {
  late Directory root;
  late SessionStore store;

  setUp(() {
    root = Directory.systemTemp.createTempSync('sessions');
    store = SessionStore(root);
  });
  tearDown(() => root.deleteSync(recursive: true));

  Directory session(String id) => Directory('${root.path}/$id')..createSync(recursive: true);

  test('caption log keeps captions and merges translations that arrive later', () async {
    final dir = session('20261216-100000');
    final log = CaptionLog(dir);
    log.addCaption(cap(0, 'привет', startSec: 2));
    log.addCaption(cap(1, 'как дела', startSec: 6));
    log.addTranslations(0, {'en': 'hello'});
    await log.close();

    final d = await store.load('20261216-100000');
    expect(d.captions.map((c) => c.ru), ['привет', 'как дела']);
    expect(d.captions[0].startMs, 2000);
    expect(d.captions[0].translations, {'en': 'hello'});
    expect(d.captions[1].translations, isEmpty);
  });

  test('a half-written last line (app killed) is skipped, earlier captions survive', () async {
    final dir = session('20261216-100000');
    File('${dir.path}/captions.jsonl')
        .writeAsStringSync('${jsonEncode({'i': 0, 's': 0, 'l': 3000, 'ru': 'один'})}\n{"i":1,"s":30');
    final d = await store.load('20261216-100000');
    expect(d.captions.single.ru, 'один');
  });

  test('list is newest first and works without meta.json (recovered recording)', () async {
    final a = session('20261215-090000');
    final b = session('20261216-110000');
    writeWav(File('${a.path}/audio.wav'), 60);
    writeWav(File('${b.path}/audio.wav'), 90);
    final log = CaptionLog(b)..addCaption(cap(0, 'сегодня мы поговорим о романе'));
    await log.close();

    final list = await store.list();
    expect(list.map((s) => s.id), ['20261216-110000', '20261215-090000']);
    expect(list.first.startedAt, DateTime(2026, 12, 16, 11));
    expect(list.first.durationSec, closeTo(90, 0.01));
    expect(list.first.captionCount, 1);
    expect(list.first.preview, 'сегодня мы поговорим о романе');
    expect(list.first.title, isNull);
  });

  test('audio saved by an earlier version, without a transcript, is told apart from silence', () async {
    final old = session('20261215-090000');
    final silent = session('20261216-110000');
    writeWav(File('${old.path}/audio.wav'), 60);
    writeWav(File('${silent.path}/audio.wav'), 5);
    await CaptionLog(silent).close(); // recorded with 2.0, nothing was said

    final byId = {for (final s in await store.list()) s.id: s};
    expect(byId['20261215-090000']!.transcribed, isFalse);
    expect(byId['20261216-110000']!.transcribed, isTrue);
    expect(byId['20261216-110000']!.captionCount, 0);
  });

  test('a new transcript replaces an interrupted one instead of adding to it', () async {
    final d = session('20261215-090000');
    final first = CaptionLog(d)..addCaption(cap(0, 'обрыв'));
    await first.close();
    final again = CaptionLog(d, fresh: true)..addCaption(cap(0, 'целиком'));
    await again.close();
    expect((await store.load('20261215-090000')).captions.map((c) => c.ru), ['целиком']);
  });

  test('folders that are not recordings are ignored', () async {
    session('not-a-session');
    File('${root.path}/stray.txt').writeAsStringSync('x');
    expect(await store.list(), isEmpty);
  });

  test('saved summary and title come back in list and load', () async {
    final dir = session('20261216-100000');
    await (CaptionLog(dir)..addCaption(cap(0, 'текст'))).close();
    await store.saveSummary('20261216-100000', title: 'Donna Tartt', summary: '- point', coveredCaptions: 1);

    expect((await store.list()).single.title, 'Donna Tartt');
    final d = await store.load('20261216-100000');
    expect(d.summary, '- point');
    expect(d.summaryCovers, 1);
  });

  test('delete removes the recording folder', () async {
    session('20261216-100000');
    await store.delete('20261216-100000');
    expect(await store.list(), isEmpty);
    expect(Directory('${root.path}/20261216-100000').existsSync(), isFalse);
  });

  test('plain text export has the title, timestamps and the chosen translations', () async {
    final dir = session('20261216-140500');
    writeWav(File('${dir.path}/audio.wav'), 125);
    final log = CaptionLog(dir)
      ..addCaption(cap(0, 'привет', startSec: 12))
      ..addTranslations(0, {'en': 'hello', 'id': 'halo'});
    await log.close();
    await store.saveSummary('20261216-140500', title: 'Greeting', summary: '- they greet', coveredCaptions: 1);

    final text = exportText(await store.load('20261216-140500'), languages: ['en']);
    expect(text, contains('Greeting'));
    expect(text, contains('16 December 2026, 14:05'));
    expect(text, contains('[00:00:12] привет'));
    expect(text, contains('EN: hello'));
    expect(text, isNot(contains('halo')));
    expect(text, contains('- they greet'));
  });

  test('JSON export round-trips the captions', () async {
    final dir = session('20261216-140500');
    await (CaptionLog(dir)
          ..addCaption(cap(0, 'привет'))
          ..addTranslations(0, {'en': 'hello'}))
        .close();
    final j = jsonDecode(exportJson(await store.load('20261216-140500'))) as Map<String, dynamic>;
    expect(j['startedAt'], '2026-12-16T14:05:00.000');
    expect((j['captions'] as List).single, {'startMs': 0, 'lengthMs': 3000, 'ru': 'привет', 'en': 'hello'});
  });
}
