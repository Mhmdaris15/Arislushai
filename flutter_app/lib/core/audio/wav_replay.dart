import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'audio_format.dart';

/// Reads a recording back as 100 ms buffers, the way the microphone delivers them, so a saved lecture can be
/// fed through chunking and recognition again: to measure speed, or to test without anyone speaking.
///
/// With [realTime], buffers come at the pace of the audio (a 90 s file takes 90 s); otherwise as fast as
/// they are read. Only 16 kHz mono PCM16 files, which is what the app records.
Stream<Float32List> wavBuffers(File wav, {bool realTime = true}) async* {
  final bytes = await wav.readAsBytes();
  final data = _dataChunk(bytes);
  const step = kSampleRate ~/ 10 * kBytesPerSample;
  final sw = Stopwatch()..start();
  var sent = 0; // samples
  for (var i = 0; i < data.length; i += step) {
    final end = i + step < data.length ? i + step : data.length - data.length % kBytesPerSample;
    if (end <= i) break;
    final buf = pcm16ToFloat32(Uint8List.sublistView(data, i, end));
    if (realTime) {
      final due = sent * 1000000 ~/ kSampleRate;
      final wait = due - sw.elapsedMicroseconds;
      if (wait > 0) await Future<void>.delayed(Duration(microseconds: wait));
    }
    sent += buf.length;
    yield buf;
  }
}

/// The audio bytes of a 16 kHz mono PCM16 WAV. Walks the chunks, so extra chunks before `data` are fine.
Uint8List _dataChunk(Uint8List bytes) {
  final b = ByteData.sublistView(bytes);
  String tag(int at) => String.fromCharCodes(bytes, at, at + 4);
  if (bytes.length < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') throw const FormatException('Not a WAV file');
  var pos = 12;
  var formatOk = false;
  while (pos + 8 <= bytes.length) {
    final id = tag(pos);
    final size = b.getUint32(pos + 4, Endian.little);
    final body = pos + 8;
    if (id == 'fmt ') {
      final pcm = b.getUint16(body, Endian.little) == 1;
      final channels = b.getUint16(body + 2, Endian.little);
      final rate = b.getUint32(body + 4, Endian.little);
      final bits = b.getUint16(body + 14, Endian.little);
      if (!pcm || channels != 1 || rate != kSampleRate || bits != 16) {
        throw FormatException('Need 16 kHz mono PCM16, got $rate Hz, $channels channel(s), $bits-bit');
      }
      formatOk = true;
    } else if (id == 'data') {
      if (!formatOk) throw const FormatException('WAV has no format chunk before its audio');
      // A crash leaves size 0 in the header (WavWriter.repairHeader fixes it); read to the end then.
      final end = size == 0 || body + size > bytes.length ? bytes.length : body + size;
      return Uint8List.sublistView(bytes, body, end);
    }
    pos = body + size + (size.isOdd ? 1 : 0);
  }
  throw const FormatException('WAV has no audio');
}
