import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';

import 'model_catalog.dart';

class DownloadProgress {
  const DownloadProgress({
    required this.packId,
    required this.received,
    required this.total,
    required this.bytesPerSecond,
  });

  final String packId;

  /// Bytes of the pack on disk so far, including files finished earlier.
  final int received;
  final int total;
  final double bytesPerSecond;
}

class ModelDownloadException implements Exception {
  ModelDownloadException(this.message, {this.network = false});

  final String message;

  /// True when the server could not be reached or the connection kept dropping (a VPN may help),
  /// false when the server answered with something wrong.
  final bool network;

  @override
  String toString() => message;
}

/// What first-run setup needs from a downloader (a fake in tests).
abstract interface class PackInstaller {
  bool isInstalled(ModelPack p);
  Future<void> ensure(ModelPack p, {void Function(DownloadProgress)? onProgress, bool Function()? cancelled});
}

/// Downloads [ModelPack]s into `<modelsRoot>/<pack.id>/`.
///
/// Each file goes to `<name>.part` first and resumes from there with an HTTP Range request; a server that
/// ignores Range restarts the file. A finished file must match its size and SHA-256 before it is renamed into
/// place. A finished pack gets a `.complete` marker naming its revision, so later launches skip hashing 225 MB.
class ModelDownloader implements PackInstaller {
  ModelDownloader(
    this.modelsRoot, {
    HttpClient Function()? client,
    this.maxAttempts = 3,
    Duration Function(int attempt)? backoff,
  }) : _newClient = client ?? HttpClient.new,
       _backoff = backoff ?? ((attempt) => Duration(seconds: 2 << attempt));

  final Directory modelsRoot;
  final int maxAttempts;
  final HttpClient Function() _newClient;
  final Duration Function(int attempt) _backoff;

  Directory _dir(ModelPack p) => Directory('${modelsRoot.path}/${p.id}');
  File _marker(ModelPack p) => File('${_dir(p).path}/.complete');

  @override
  bool isInstalled(ModelPack p) {
    final marker = _marker(p);
    if (!marker.existsSync()) return false;
    try {
      final json = jsonDecode(marker.readAsStringSync()) as Map<String, Object?>;
      if (json['revision'] != p.revision) return false;
    } on FormatException {
      return false;
    }
    return p.files.every((f) => File('${_dir(p).path}/${f.name}').existsSync());
  }

  /// Makes sure every file of [p] is present and verified. Throws [ModelDownloadException].
  @override
  Future<void> ensure(
    ModelPack p, {
    void Function(DownloadProgress)? onProgress,
    bool Function()? cancelled,
  }) async {
    if (isInstalled(p)) {
      onProgress?.call(DownloadProgress(packId: p.id, received: p.bytes, total: p.bytes, bytesPerSecond: 0));
      return;
    }
    final dir = _dir(p);
    await dir.create(recursive: true);
    var done = 0;
    for (final f in p.files) {
      final target = File('${dir.path}/${f.name}');
      // A file already in place (pushed with adb, or finished before a crash) is kept if it verifies.
      if (!(target.existsSync() && target.lengthSync() == f.bytes && await _sha256(target) == f.sha256)) {
        await _download(p, f, target, done, onProgress, cancelled);
      }
      done += f.bytes;
      onProgress?.call(DownloadProgress(packId: p.id, received: done, total: p.bytes, bytesPerSecond: 0));
    }
    await _marker(p).writeAsString(
      jsonEncode({
        'revision': p.revision,
        'files': [for (final f in p.files) f.name],
      }),
    );
  }

  Future<void> _download(
    ModelPack p,
    ModelFile f,
    File target,
    int doneBefore,
    void Function(DownloadProgress)? onProgress,
    bool Function()? cancelled,
  ) async {
    final part = File('${target.path}.part');
    Object? lastError;
    var network = false;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (attempt > 0) await Future<void>.delayed(_backoff(attempt));
      try {
        await _fetch(p, f, part, doneBefore, onProgress, cancelled);
        if (part.lengthSync() != f.bytes) {
          throw const _Truncated();
        }
        if (await _sha256(part) != f.sha256) {
          await part.delete();
          lastError = 'checksum mismatch';
          network = false;
          continue;
        }
        if (target.existsSync()) await target.delete();
        await part.rename(target.path);
        return;
      } on _Truncated {
        lastError = 'connection dropped';
        network = true;
      } on _BadStatus catch (e) {
        lastError = 'server answered ${e.code}';
        network = false;
      } on IOException catch (e) {
        lastError = e;
        network = true;
      } on ModelDownloadException {
        rethrow; // cancelled
      }
    }
    throw ModelDownloadException(
      'Could not download ${f.name} after $maxAttempts attempts ($lastError).',
      network: network,
    );
  }

  Future<void> _fetch(
    ModelPack p,
    ModelFile f,
    File part,
    int doneBefore,
    void Function(DownloadProgress)? onProgress,
    bool Function()? cancelled,
  ) async {
    var have = part.existsSync() ? part.lengthSync() : 0;
    if (have > f.bytes) {
      await part.delete();
      have = 0;
    }
    final client = _newClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.getUrl(f.url);
      req.headers.set(HttpHeaders.userAgentHeader, 'Arislushai');
      if (have > 0) req.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
      final res = await req.close();
      final IOSink sink;
      if (res.statusCode == HttpStatus.partialContent && have > 0) {
        sink = part.openWrite(mode: FileMode.append);
      } else if (res.statusCode == HttpStatus.ok) {
        have = 0; // the server sent the whole file: start over
        sink = part.openWrite();
      } else {
        await res.drain<void>();
        throw _BadStatus(res.statusCode);
      }
      final started = DateTime.now();
      var got = 0;
      var lastReport = started;
      try {
        await for (final chunk in res.timeout(const Duration(seconds: 30))) {
          if (cancelled?.call() ?? false) throw ModelDownloadException('Cancelled');
          sink.add(chunk);
          got += chunk.length;
          final now = DateTime.now();
          if (onProgress != null && now.difference(lastReport).inMilliseconds >= 250) {
            lastReport = now;
            final secs = now.difference(started).inMicroseconds / 1e6;
            onProgress(
              DownloadProgress(
                packId: p.id,
                received: doneBefore + have + got,
                total: p.bytes,
                bytesPerSecond: secs > 0 ? got / secs : 0,
              ),
            );
          }
        }
      } on TimeoutException {
        throw const _Truncated();
      } finally {
        await sink.close();
      }
    } on HttpException {
      throw const _Truncated();
    } finally {
      client.close(force: true);
    }
  }

  static Future<String> _sha256(File f) {
    final path = f.path;
    return Isolate.run(() async => (await sha256.bind(File(path).openRead()).first).toString());
  }
}

class _Truncated implements Exception {
  const _Truncated();
}

class _BadStatus implements Exception {
  const _BadStatus(this.code);
  final int code;
}
