import 'dart:typed_data';

/// Everything in the pipeline is 16 kHz mono: what GigaAM and Silero VAD expect.
const int kSampleRate = 16000;

/// PCM16: two bytes per sample, little-endian.
const int kBytesPerSample = 2;

int secondsToSamples(double seconds) => (seconds * kSampleRate).round();

double samplesToSeconds(int samples) => samples / kSampleRate;

/// Little-endian PCM16 bytes to floats in [-1, 1), the format the VAD and recogniser take.
Float32List pcm16ToFloat32(Uint8List bytes) {
  final view = ByteData.sublistView(bytes);
  final out = Float32List(bytes.length ~/ kBytesPerSample);
  for (var i = 0; i < out.length; i++) {
    out[i] = view.getInt16(i * kBytesPerSample, Endian.little) / 32768.0;
  }
  return out;
}

/// Keeps stream chunks whole-sample. A platform buffer may end in the middle of a sample;
/// the stray byte is held back and prepended to the next chunk, so the WAV on disk and the
/// float stream never shift by one byte (which would turn the audio into noise).
class Pcm16Aligner {
  int? _carry;

  Uint8List align(Uint8List chunk) {
    final carry = _carry;
    final total = chunk.length + (carry == null ? 0 : 1);
    final even = total - (total % kBytesPerSample);
    final out = Uint8List(even);
    var o = 0;
    var i = 0;
    if (carry != null && even > 0) {
      out[o++] = carry;
    }
    while (o < even) {
      out[o++] = chunk[i++];
    }
    if (total.isOdd) {
      // The last byte stays behind: either the leftover from this chunk, or the old carry
      // when this chunk was empty.
      _carry = i < chunk.length ? chunk[i] : carry;
    } else {
      _carry = null;
    }
    return out;
  }
}
