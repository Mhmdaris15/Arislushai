import 'dart:convert';
import 'dart:io';

import '../asr/asr_engine.dart';
import '../audio/audio_format.dart';

/// One caption as saved: when it was said (ms from the start of the recording), the Russian text, its translations.
class SavedCaption {
  const SavedCaption({
    required this.index,
    required this.startMs,
    required this.lengthMs,
    required this.ru,
    this.translations = const {},
  });

  final int index;
  final int startMs;
  final int lengthMs;
  final String ru;
  final Map<String, String> translations;
}

/// What the History list shows for one recording, without loading its captions' translations.
class SessionInfo {
  const SessionInfo({
    required this.id,
    required this.startedAt,
    required this.durationSec,
    required this.captionCount,
    required this.preview,
    this.title,
    this.transcribed = true,
  });

  /// The folder name, `yyyyMMdd-HHmmss` of the start.
  final String id;
  final DateTime startedAt;
  final double durationSec;
  final int captionCount;

  /// The first words said, for a recording without an AI title.
  final String preview;
  final String? title;

  /// False for audio saved by the 2.0 preview, which kept no transcript; such a recording can be transcribed later.
  final bool transcribed;
}

/// A whole recording: its info, every caption, and its summary if one was made.
class SessionDetail {
  const SessionDetail({required this.info, required this.captions, this.summary, this.summaryCovers = 0});

  final SessionInfo info;
  final List<SavedCaption> captions;
  final String? summary;

  /// How many captions [summary] covers; a later summary sends only what came after.
  final int summaryCovers;
}

/// Appends captions to `captions.jsonl` as they arrive, one line each, so a killed app loses at most the caption being
/// written. Translations arrive later and are appended as their own lines, merged on load.
class CaptionLog {
  /// [fresh] starts the file over, for transcribing a recording again after an interrupted attempt.
  CaptionLog(Directory sessionDir, {bool fresh = false})
    : _sink = File('${sessionDir.path}/captions.jsonl').openWrite(mode: fresh ? FileMode.write : FileMode.append);

  final IOSink _sink;
  var _closed = false;

  void addCaption(Caption c) => _line({
    'i': c.index,
    's': c.startSample * 1000 ~/ kSampleRate,
    'l': c.lengthSamples * 1000 ~/ kSampleRate,
    'ru': c.text,
  });

  void addTranslations(int index, Map<String, String> tr) {
    if (tr.isNotEmpty) _line({'i': index, 'tr': tr});
  }

  void _line(Map<String, Object> m) {
    if (_closed) return;
    _sink.writeln(jsonEncode(m));
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _sink.flush();
    await _sink.close();
  }
}

/// Saved recordings, read straight from their folders under `sessions/`.
class SessionStore {
  SessionStore(this.root);

  final Directory root;

  static final _id = RegExp(r'^(\d{4})(\d\d)(\d\d)-(\d\d)(\d\d)(\d\d)$');

  /// The start time encoded in a folder name, or null if the folder is not a recording.
  static DateTime? parseId(String id) {
    final m = _id.firstMatch(id);
    if (m == null) return null;
    final p = [for (var i = 1; i <= 6; i++) int.parse(m[i]!)];
    return DateTime(p[0], p[1], p[2], p[3], p[4], p[5]);
  }

  /// Newest first.
  Future<List<SessionInfo>> list() async {
    if (!root.existsSync()) return const [];
    final out = <SessionInfo>[];
    for (final e in root.listSync()) {
      if (e is! Directory) continue;
      final id = e.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (parseId(id) == null) continue;
      out.add((await _read(id)).info);
    }
    out.sort((a, b) => b.id.compareTo(a.id));
    return out;
  }

  Future<SessionDetail> load(String id) => _read(id);

  Future<void> saveSummary(
    String id, {
    required String title,
    required String summary,
    required int coveredCaptions,
  }) async {
    final meta = _meta(id)
      ..['title'] = title
      ..['summary'] = summary
      ..['summaryCovers'] = coveredCaptions;
    await _metaFile(id).writeAsString(jsonEncode(meta));
  }

  Future<void> delete(String id) async {
    final d = Directory('${root.path}/$id');
    if (d.existsSync()) await d.delete(recursive: true);
  }

  File _metaFile(String id) => File('${root.path}/$id/meta.json');

  Map<String, Object?> _meta(String id) {
    final f = _metaFile(id);
    if (!f.existsSync()) return {};
    try {
      return Map<String, Object?>.from(jsonDecode(f.readAsStringSync()) as Map);
    } on FormatException {
      return {};
    }
  }

  Future<SessionDetail> _read(String id) async {
    final dir = '${root.path}/$id';
    final log = File('$dir/captions.jsonl');
    final captions = log.existsSync() ? parseLog(await log.readAsString()) : const <SavedCaption>[];
    final wav = File('$dir/audio.wav');
    // The WAV header's sizes are only final after a clean stop; the file length is right either way.
    final duration = wav.existsSync() ? (wav.lengthSync() - 44).clamp(0, 1 << 40) / (kSampleRate * 2) : 0.0;
    final meta = _meta(id);
    final title = (meta['title'] as String?)?.trim();
    return SessionDetail(
      info: SessionInfo(
        id: id,
        startedAt: parseId(id)!,
        durationSec: duration.toDouble(),
        captionCount: captions.length,
        preview: captions.map((c) => c.ru).take(6).join(' '),
        title: title == null || title.isEmpty ? null : title,
        transcribed: log.existsSync(),
      ),
      captions: captions,
      summary: meta['summary'] as String?,
      summaryCovers: (meta['summaryCovers'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Reads a `captions.jsonl`; skips lines it cannot parse (a write cut short by a killed app).
List<SavedCaption> parseLog(String text) {
  final byIndex = <int, SavedCaption>{};
  for (final line in const LineSplitter().convert(text)) {
    final Map<String, dynamic> m;
    try {
      m = jsonDecode(line) as Map<String, dynamic>;
    } on FormatException {
      continue;
    }
    final i = m['i'];
    if (i is! int) continue;
    if (m['ru'] is String) {
      byIndex[i] = SavedCaption(
        index: i,
        startMs: (m['s'] as num?)?.toInt() ?? 0,
        lengthMs: (m['l'] as num?)?.toInt() ?? 0,
        ru: m['ru'] as String,
        translations: byIndex[i]?.translations ?? const {},
      );
    } else if (m['tr'] is Map && byIndex[i] != null) {
      final c = byIndex[i]!;
      byIndex[i] = SavedCaption(
        index: i,
        startMs: c.startMs,
        lengthMs: c.lengthMs,
        ru: c.ru,
        translations: {...c.translations, ...Map<String, String>.from(m['tr'] as Map)},
      );
    }
  }
  return byIndex.values.toList()..sort((a, b) => a.index.compareTo(b.index));
}

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String _two(int n) => n.toString().padLeft(2, '0');

/// "16 December 2026, 14:05".
String formatDateTime(DateTime t) => '${t.day} ${_months[t.month - 1]} ${t.year}, ${_two(t.hour)}:${_two(t.minute)}';

/// "00:01:05" from milliseconds.
String formatClock(int ms) {
  final s = ms ~/ 1000;
  return '${_two(s ~/ 3600)}:${_two(s ~/ 60 % 60)}:${_two(s % 60)}';
}

/// "47 min", or "35 s" for very short recordings.
String formatLength(double sec) => sec < 60 ? '${sec.round()} s' : '${(sec / 60).round()} min';

/// A transcript to read or paste anywhere: title, date, summary, then every caption with the chosen translations.
String exportText(SessionDetail d, {required List<String> languages}) {
  final b = StringBuffer()
    ..writeln(d.info.title ?? 'Lecture')
    ..writeln('${formatDateTime(d.info.startedAt)}, ${formatLength(d.info.durationSec)}')
    ..writeln();
  if (d.summary != null && d.summary!.trim().isNotEmpty) {
    b
      ..writeln('Summary')
      ..writeln(d.summary!.trim())
      ..writeln();
  }
  for (final c in d.captions) {
    b.writeln('[${formatClock(c.startMs)}] ${c.ru}');
    for (final l in languages) {
      final t = c.translations[l];
      if (t != null) b.writeln('  ${l.toUpperCase()}: $t');
    }
  }
  return b.toString();
}

/// Everything saved about a recording, for other tools.
String exportJson(SessionDetail d) => const JsonEncoder.withIndent('  ').convert({
  'id': d.info.id,
  'startedAt': d.info.startedAt.toIso8601String(),
  'durationSec': double.parse(d.info.durationSec.toStringAsFixed(1)),
  if (d.info.title != null) 'title': d.info.title,
  if (d.summary != null) 'summary': d.summary,
  'captions': [
    for (final c in d.captions) {'startMs': c.startMs, 'lengthMs': c.lengthMs, 'ru': c.ru, ...c.translations},
  ],
});
