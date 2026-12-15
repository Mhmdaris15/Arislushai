/// The models the app downloads by itself, pinned to exact files.
///
/// Sources are the originals (owner's decision, 2026-12-15): Hugging Face for GigaAM, the sherpa-onnx release
/// page for Silero VAD. Never mirror them on the project's GitHub releases or bundle them in the APK.
/// Licenses and model notes: MODELS.md.
library;

class ModelFile {
  const ModelFile({required this.name, required this.url, required this.bytes, required this.sha256});

  /// File name inside the pack folder.
  final String name;
  final Uri url;
  final int bytes;

  /// Lower-case hex SHA-256 of the whole file.
  final String sha256;
}

class ModelPack {
  const ModelPack({required this.id, required this.title, required this.revision, required this.files});

  /// Folder name under `models/`, the same as `scripts/push-models.ps1` uses.
  final String id;
  final String title;

  /// Changes when the files change; a pack installed from another revision is downloaded again.
  final String revision;
  final List<ModelFile> files;

  int get bytes => files.fold(0, (sum, f) => sum + f.bytes);
}

const _gigaRepo = 'csukuangfj/sherpa-onnx-nemo-transducer-giga-am-v3-russian-2025-12-16';
const _gigaRev = '0424d62637b37d8b7b1eb0f75a04d78dec55fdcc';

Uri _hf(String file) => Uri.https('huggingface.co', '/$_gigaRepo/resolve/$_gigaRev/$file');

final kVadPack = ModelPack(
  id: 'vad',
  title: 'Voice detector (Silero VAD v5)',
  revision: 'sherpa-onnx asr-models silero_vad_v5',
  files: [
    ModelFile(
      name: 'silero_vad_v5.onnx',
      url: Uri.https('github.com', '/k2-fsa/sherpa-onnx/releases/download/asr-models/silero_vad_v5.onnx'),
      bytes: 2313101,
      sha256: '6b99cbfd39246b6706f98ec13c7c50c6b299181f2474fa05cbc8046acc274396',
    ),
  ],
);

final kGigaTransducerPack = ModelPack(
  id: 'giga-v3-transducer',
  title: 'Russian speech recognition (GigaAM v3)',
  revision: _gigaRev,
  files: [
    ModelFile(
      name: 'encoder.int8.onnx',
      url: _hf('encoder.int8.onnx'),
      bytes: 224570814,
      sha256: '0ec54e5f130a91c0f228d21795ede10b31c992a1f73e45dcd827e843a71a9b50',
    ),
    ModelFile(
      name: 'decoder.onnx',
      url: _hf('decoder.onnx'),
      bytes: 3331651,
      sha256: '5d1cfef155d8e07f213bd2f3229b5f6c5c29355c7fa5c1b9eb62cb1925725254',
    ),
    ModelFile(
      name: 'joiner.onnx',
      url: _hf('joiner.onnx'),
      bytes: 1440448,
      sha256: 'fd1d02f45c2ad3d6b67cc149811ad794ab4b020ed49a0a9e2790a8619d1cddd8',
    ),
    ModelFile(
      name: 'tokens.txt',
      url: _hf('tokens.txt'),
      bytes: 196,
      sha256: '17cc514451bcceac9c280068c71502f8448f99e9fb1456b8d0761651fd0392f2',
    ),
    ModelFile(
      name: 'LICENSE',
      url: _hf('LICENSE'),
      bytes: 1070,
      sha256: 'f00de6715714c7a63d08639cdbfaa40224eefc407302614bd19f1a8b98c875aa',
    ),
  ],
);

/// What the app needs before it can record and transcribe.
List<ModelPack> requiredPacks() => [kVadPack, kGigaTransducerPack];
