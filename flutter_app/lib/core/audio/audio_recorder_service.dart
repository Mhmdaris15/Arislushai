import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

import 'audio_format.dart';
import 'wav_writer.dart';

enum RecorderStatus {
  idle,
  starting,
  recording,

  /// Paused by the user.
  paused,

  /// Paused by Android because another app took the microphone (a phone call, a voice note).
  interrupted,
  stopping,
}

/// Captures 16 kHz mono PCM16 from the microphone.
///
/// Every buffer is written to `audio.wav` first and only then handed to [samples], so the
/// recording on disk never depends on how fast recognition keeps up.
class AudioRecorderService {
  AudioRecorderService({AudioRecorder? recorder}) : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;
  final _samples = StreamController<Float32List>.broadcast();
  final _aligner = Pcm16Aligner();

  /// What the recorder is doing now; the UI listens to it.
  final status = ValueNotifier(RecorderStatus.idle);

  /// Input level of the latest buffer, 0..1 (RMS, scaled so normal speech reaches ~0.5).
  final level = ValueNotifier(0.0);

  /// Set when writing the WAV fails. Recording stops: audio that cannot be saved must not be
  /// silently transcribed as if it were.
  final error = ValueNotifier<Object?>(null);

  WavWriter? _wav;
  StreamSubscription<Uint8List>? _audioSub;
  StreamSubscription<RecordState>? _stateSub;
  bool _pausedByUser = false;

  /// Audio as float samples, in recording order. Broadcast: subscribe before [start].
  Stream<Float32List> get samples => _samples.stream;

  /// Audio saved so far.
  Duration get recorded => _wav?.duration ?? Duration.zero;

  File? get wavFile => _wav?.file;

  /// Asks for the microphone permission if it was not granted yet.
  Future<bool> ensurePermission() => _recorder.hasPermission();

  Future<void> start(File wavFile) async {
    if (status.value != RecorderStatus.idle) throw StateError('Recorder is ${status.value.name}');
    status.value = RecorderStatus.starting;
    error.value = null;
    _pausedByUser = false;
    try {
      _wav = await WavWriter.create(wavFile);
      final stream = await _recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: kSampleRate,
          numChannels: 1,
          // Same source as the Kotlin app, whose latency and accuracy numbers were measured with it.
          androidConfig: AndroidRecordConfig(audioSource: AndroidAudioSource.mic),
          // Never pause for other apps, like the Kotlin app, which never asked for audio focus. With
          // `pause`, a WhatsApp call paused recording at the first ring and nothing resumed it, so the
          // rest of the lecture was lost (tested 2026-12-15 on a Galaxy A54). With `none`, recording
          // keeps running through a WhatsApp call: Android feeds it exact zeros while the call holds
          // the microphone, so no call audio is recorded and the WAV keeps real-time timestamps.
          // `none` makes the plugin skip audio focus entirely.
          audioInterruption: AudioInterruptionMode.none,
        ),
      );
      _stateSub = _recorder.onStateChanged().listen(_onRecorderState);
      _audioSub = stream.listen(_onPcm, onError: _fail);
      status.value = RecorderStatus.recording;
    } catch (e) {
      await _wav?.close();
      _wav = null;
      status.value = RecorderStatus.idle;
      rethrow;
    }
  }

  void _onPcm(Uint8List chunk) {
    final wav = _wav;
    if (wav == null) return;
    final pcm = _aligner.align(chunk);
    if (pcm.isEmpty) return;
    wav.write(pcm).catchError(_fail); // disk first ...
    final floats = pcm16ToFloat32(pcm);
    level.value = _rmsLevel(floats);
    _samples.add(floats); // ... then recognition
  }

  /// Android pauses and resumes the plugin on its own; this keeps [status] in step and decides
  /// what happens when the pause was not the user's.
  void _onRecorderState(RecordState state) {
    switch (state) {
      case RecordState.record:
        status.value = RecorderStatus.recording;
      case RecordState.stop:
        break; // stop() handles its own status
      case RecordState.pause:
        if (_pausedByUser) {
          status.value = RecorderStatus.paused;
          return;
        }
        // Recording never pauses for other apps (AudioInterruptionMode.none), so this should not
        // happen. If the system pauses it anyway, show it, and the user can tap Resume.
        status.value = RecorderStatus.interrupted;
    }
  }

  Future<void> pause() async {
    _pausedByUser = true;
    await _recorder.pause();
  }

  Future<void> resume() async {
    _pausedByUser = false;
    await _recorder.resume();
  }

  /// Stops recording and finalises the WAV. Returns the saved file, if any.
  Future<File?> stop() async {
    if (status.value == RecorderStatus.idle || status.value == RecorderStatus.stopping) return null;
    status.value = RecorderStatus.stopping;
    final wav = _wav;
    try {
      await _recorder.stop();
    } finally {
      await _audioSub?.cancel();
      await _stateSub?.cancel();
      _audioSub = null;
      _stateSub = null;
      _wav = null;
      await wav?.close();
      level.value = 0;
      status.value = RecorderStatus.idle;
    }
    return wav?.file;
  }

  void _fail(Object e) {
    if (error.value != null) return;
    error.value = e;
    debugPrint('AudioRecorderService: $e');
    unawaited(stop());
  }

  Future<void> dispose() async {
    await stop();
    await _samples.close();
    await _recorder.dispose();
    status.dispose();
    level.dispose();
    error.dispose();
  }
}

double _rmsLevel(Float32List s) {
  if (s.isEmpty) return 0;
  var sum = 0.0;
  for (final x in s) {
    sum += x * x;
  }
  final rms = math.sqrt(sum / s.length);
  // Speech RMS is typically 0.02-0.1; a square root spreads that over the bar height.
  return math.min(1.0, math.sqrt(rms) * 1.6);
}
