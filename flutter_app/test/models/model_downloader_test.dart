import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:arislushai/core/models/model_catalog.dart';
import 'package:arislushai/core/models/model_downloader.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// Serves fixed files over HTTP with Range support, and records what it was asked.
class FakeHost {
  FakeHost(this.files);

  final Map<String, Uint8List> files;
  late HttpServer _server;
  final requests = <String>[]; // "<path> <range header or ->"
  bool ignoreRange = false;
  int failNext = 0; // drop this many requests mid-body
  final Map<String, Uint8List> overrides = {};

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen(_handle);
  }

  Uri url(String name) => Uri.parse('http://127.0.0.1:${_server.port}/$name');

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest req) async {
    final name = req.uri.path.substring(1);
    final range = req.headers.value(HttpHeaders.rangeHeader);
    requests.add('$name ${range ?? '-'}');
    final body = overrides[name] ?? files[name];
    final res = req.response;
    if (body == null) {
      res.statusCode = 404;
      await res.close();
      return;
    }
    var start = 0;
    if (range != null && !ignoreRange) {
      start = int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!);
      res.statusCode = HttpStatus.partialContent;
      res.headers.set(HttpHeaders.contentRangeHeader, 'bytes $start-${body.length - 1}/${body.length}');
    }
    final part = body.sublist(start);
    res.contentLength = part.length;
    if (failNext > 0) {
      failNext--;
      // Headers promise the whole body; send half of it and cut the connection.
      final socket = await res.detachSocket();
      socket.add(part.sublist(0, part.length ~/ 2));
      await socket.flush();
      socket.destroy();
      return;
    }
    res.add(part);
    await res.close();
  }
}

Uint8List bytesOf(int n, int seed) => Uint8List.fromList([for (var i = 0; i < n; i++) (i * 31 + seed) % 251]);

String sha(List<int> b) => sha256.convert(b).toString();

void main() {
  late Directory root;
  late FakeHost host;
  late ModelPack pack;
  final a = bytesOf(300000, 1);
  final b = bytesOf(1000, 2);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('models');
    host = FakeHost({'a.onnx': a, 'b.txt': b});
    await host.start();
    pack = ModelPack(
      id: 'test-pack',
      title: 'Test pack',
      revision: 'rev1',
      files: [
        ModelFile(name: 'a.onnx', url: host.url('a.onnx'), bytes: a.length, sha256: sha(a)),
        ModelFile(name: 'b.txt', url: host.url('b.txt'), bytes: b.length, sha256: sha(b)),
      ],
    );
  });

  tearDown(() async {
    await host.stop();
    await root.delete(recursive: true);
  });

  ModelDownloader downloader({int attempts = 3}) =>
      ModelDownloader(root, maxAttempts: attempts, backoff: (_) => Duration.zero);

  File file(String name) => File('${root.path}/test-pack/$name');

  test('downloads, verifies and marks a pack', () async {
    final d = downloader();
    expect(d.isInstalled(pack), isFalse);
    final progress = <DownloadProgress>[];
    await d.ensure(pack, onProgress: progress.add);

    expect(file('a.onnx').readAsBytesSync(), a);
    expect(file('b.txt').readAsBytesSync(), b);
    final marker = jsonDecode(file('.complete').readAsStringSync()) as Map<String, Object?>;
    expect(marker['revision'], 'rev1');
    expect(d.isInstalled(pack), isTrue);
    expect(progress.last.received, pack.bytes);
    expect(progress.last.total, pack.bytes);
    expect(File('${file('a.onnx').path}.part').existsSync(), isFalse);
  });

  test('resumes from partial file', () async {
    await Directory('${root.path}/test-pack').create(recursive: true);
    await File('${file('a.onnx').path}.part').writeAsBytes(a.sublist(0, 100000));
    await downloader().ensure(pack);

    expect(host.requests, contains('a.onnx bytes=100000-'));
    expect(file('a.onnx').readAsBytesSync(), a);
  });

  test('restarts when server ignores range', () async {
    host.ignoreRange = true;
    await Directory('${root.path}/test-pack').create(recursive: true);
    await File('${file('a.onnx').path}.part').writeAsBytes(a.sublist(0, 100000));
    await downloader().ensure(pack);

    expect(file('a.onnx').readAsBytesSync(), a);
  });

  test('rejects checksum mismatch', () async {
    host.overrides['a.onnx'] = bytesOf(a.length, 9); // right size, wrong content
    await expectLater(downloader(attempts: 2).ensure(pack), throwsA(isA<ModelDownloadException>()));

    expect(file('a.onnx').existsSync(), isFalse);
    expect(File('${file('a.onnx').path}.part').existsSync(), isFalse);
    expect(file('.complete').existsSync(), isFalse);
    expect(host.requests.where((r) => r.startsWith('a.onnx')), hasLength(2));
  });

  test('retries network errors then succeeds', () async {
    host.failNext = 2;
    await downloader().ensure(pack);

    expect(file('a.onnx').readAsBytesSync(), a);
    expect(host.requests.where((r) => r.startsWith('a.onnx')).length, greaterThanOrEqualTo(3));
  });

  test('gives up after maxAttempts network errors and says so', () async {
    host.failNext = 99;
    final e = await downloader(attempts: 2).ensure(pack).then<Object?>((_) => null, onError: (Object e) => e);

    expect(e, isA<ModelDownloadException>());
    expect((e! as ModelDownloadException).network, isTrue);
  });

  test('adopts verified existing files', () async {
    await Directory('${root.path}/test-pack').create(recursive: true);
    await file('a.onnx').writeAsBytes(a);
    await file('b.txt').writeAsBytes(b);
    await downloader().ensure(pack);

    expect(host.requests, isEmpty);
    expect(file('.complete').existsSync(), isTrue);
  });

  test('isInstalled false when marker revision differs', () async {
    final d = downloader();
    await d.ensure(pack);
    final newer = ModelPack(id: pack.id, title: pack.title, revision: 'rev2', files: pack.files);

    expect(d.isInstalled(newer), isFalse);
  });

  test('catalog lists the required packs with pinned sources', () {
    final packs = requiredPacks();
    expect(packs.map((p) => p.id), ['vad', 'giga-v3-transducer']);
    expect(kGigaTransducerPack.bytes, 224570814 + 3331651 + 1440448 + 196 + 1070);
    for (final f in kGigaTransducerPack.files) {
      expect(f.url.toString(), contains('0424d62637b37d8b7b1eb0f75a04d78dec55fdcc'));
      expect(f.sha256, hasLength(64));
    }
    expect(kVadPack.files.single.sha256, '6b99cbfd39246b6706f98ec13c7c50c6b299181f2474fa05cbc8046acc274396');
  });
}
