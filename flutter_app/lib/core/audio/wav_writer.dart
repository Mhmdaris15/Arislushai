import 'dart:io';
import 'dart:typed_data';

import 'audio_format.dart';

const int kWavHeaderBytes = 44;

/// The 44-byte header of a PCM16 mono 16 kHz WAV holding [dataBytes] of audio.
Uint8List wavHeader(int dataBytes) {
  final h = ByteData(kWavHeaderBytes);
  void tag(int offset, String s) {
    for (var i = 0; i < 4; i++) {
      h.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  h.setUint32(4, 36 + dataBytes, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  h.setUint32(16, 16, Endian.little); // fmt chunk size
  h.setUint16(20, 1, Endian.little); // PCM
  h.setUint16(22, 1, Endian.little); // mono
  h.setUint32(24, kSampleRate, Endian.little);
  h.setUint32(28, kSampleRate * kBytesPerSample, Endian.little); // byte rate
  h.setUint16(32, kBytesPerSample, Endian.little); // block align
  h.setUint16(34, 16, Endian.little); // bits per sample
  tag(36, 'data');
  h.setUint32(40, dataBytes, Endian.little);
  return h.buffer.asUint8List();
}

/// Streams PCM16 audio to a WAV file as it is recorded.
///
/// Audio reaches the disk before any recognition, so a slow phone builds a queue instead of
/// losing audio. The header is written with zero sizes and patched by [close]; if the app is
/// killed first, [repairHeader] restores the sizes from the file length.
class WavWriter {
  WavWriter._(this.file, this._raf);

  final File file;
  final RandomAccessFile _raf;
  int _dataBytes = 0;
  bool _closed = false;

  // A RandomAccessFile allows one pending operation at a time; chaining keeps writes in order.
  Future<void> _pending = Future.value();

  static Future<WavWriter> create(File file) async {
    await file.parent.create(recursive: true);
    final raf = await file.open(mode: FileMode.write);
    await raf.writeFrom(wavHeader(0));
    return WavWriter._(file, raf);
  }

  int get dataBytes => _dataBytes;

  Duration get duration =>
      Duration(microseconds: _dataBytes * 1000000 ~/ (kSampleRate * kBytesPerSample));

  /// Appends little-endian PCM16 bytes (an even number of them).
  Future<void> write(Uint8List pcm16) {
    if (_closed) throw StateError('WavWriter is closed');
    if (pcm16.length.isOdd) throw ArgumentError('PCM16 data must be whole samples');
    _dataBytes += pcm16.length;
    return _pending = _pending.then((_) => _raf.writeFrom(pcm16));
  }

  /// Waits for queued writes, writes the real sizes into the header and closes the file.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _pending;
    await _raf.setPosition(0);
    await _raf.writeFrom(wavHeader(_dataBytes));
    await _raf.close();
  }

  /// Rewrites the header of a WAV left behind by a crash, from the file's length.
  /// Returns the number of audio bytes kept (a trailing half sample is ignored).
  static Future<int> repairHeader(File file) async {
    final raf = await file.open(mode: FileMode.append);
    try {
      final length = await raf.length();
      if (length < kWavHeaderBytes) {
        throw FormatException('Too short to be a WAV file: $length bytes');
      }
      final data = (length - kWavHeaderBytes) & ~1;
      await raf.setPosition(0);
      await raf.writeFrom(wavHeader(data));
      return data;
    } finally {
      await raf.close();
    }
  }
}
