import 'package:arislushai/core/models/model_catalog.dart';
import 'package:arislushai/core/models/model_downloader.dart';
import 'package:arislushai/features/setup/setup_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeInstaller implements PackInstaller {
  FakeInstaller(this.installed);

  final Set<String> installed;
  final ensured = <String>[];
  int failuresLeft = 0;

  @override
  bool isInstalled(ModelPack p) => installed.contains(p.id);

  @override
  Future<void> ensure(ModelPack p, {void Function(DownloadProgress)? onProgress, bool Function()? cancelled}) async {
    ensured.add(p.id);
    if (failuresLeft > 0) {
      failuresLeft--;
      throw ModelDownloadException('Could not download x', network: true);
    }
    onProgress?.call(DownloadProgress(packId: p.id, received: p.bytes ~/ 2, total: p.bytes, bytesPerSecond: 1e6));
    onProgress?.call(DownloadProgress(packId: p.id, received: p.bytes, total: p.bytes, bytesPerSecond: 1e6));
    installed.add(p.id);
  }
}

ModelPack pack(String id, int bytes) => ModelPack(
  id: id,
  title: id,
  revision: 'r',
  files: [ModelFile(name: 'f', url: Uri.parse('http://x/f'), bytes: bytes, sha256: '0' * 64)],
);

void main() {
  final packs = [pack('vad', 2000000), pack('asr', 230000000)];

  SetupController controller(FakeInstaller i, {bool mobile = false}) =>
      SetupController(i, packs: packs, isOnMobileData: () async => mobile);

  test('done immediately when all installed', () async {
    final i = FakeInstaller({'vad', 'asr'});
    final c = controller(i);
    await c.run();

    expect(c.phase, SetupPhase.done);
    expect(i.ensured, isEmpty);
  });

  test('waits for consent on mobile data and says how much', () async {
    final i = FakeInstaller({'vad'});
    final c = controller(i, mobile: true);
    await c.run();

    expect(c.phase, SetupPhase.needsConsent);
    expect(c.missingBytes, 230000000);
    expect(i.ensured, isEmpty);
  });

  test('downloads after consent', () async {
    final i = FakeInstaller({});
    final c = controller(i, mobile: true);
    await c.run();
    await c.allowMobileData();

    expect(c.phase, SetupPhase.done);
    expect(i.ensured, ['vad', 'asr']);
    expect(c.fraction, 1.0);
  });

  test('downloads without asking on Wi-Fi and reports progress', () async {
    final i = FakeInstaller({});
    final c = controller(i);
    final fractions = <double>[];
    c.addListener(() => fractions.add(c.fraction));
    await c.run();

    expect(c.phase, SetupPhase.done);
    expect(fractions, isNotEmpty);
    expect(fractions, orderedEquals([...fractions]..sort()));
  });

  test('failed shows VPN tip', () async {
    final i = FakeInstaller({})..failuresLeft = 1;
    final c = controller(i);
    await c.run();

    expect(c.phase, SetupPhase.failed);
    expect(c.error, contains('VPN'));
  });

  test('retry after failure', () async {
    final i = FakeInstaller({})..failuresLeft = 1;
    final c = controller(i);
    await c.run();
    await c.run();

    expect(c.phase, SetupPhase.done);
    expect(c.error, isNull);
  });

  test('language packs download after the models', () async {
    final i = FakeInstaller({});
    final order = <String>[];
    final c = SetupController(
      i,
      packs: packs,
      isOnMobileData: () async => false,
      languagePacks: () async => order.add('lang after ${i.ensured.length} packs'),
    );
    await c.run();

    expect(c.phase, SetupPhase.done);
    expect(order, ['lang after 2 packs']);
  });

  test('language packs run even when the models are already installed', () async {
    var ran = 0;
    final c = SetupController(
      FakeInstaller({'vad', 'asr'}),
      packs: packs,
      isOnMobileData: () async => false,
      languagePacks: () async => ran++,
    );
    await c.run();

    expect(c.phase, SetupPhase.done);
    expect(ran, 1);
  });

  test('on first run a failed language pack shows retry with the VPN tip', () async {
    var fail = true;
    final c = SetupController(
      FakeInstaller({}),
      packs: packs,
      isOnMobileData: () async => false,
      languagePacks: () async {
        if (fail) throw StateError('Could not download the id language pack');
      },
    );
    await c.run();
    expect(c.phase, SetupPhase.failed);
    expect(c.error, contains('VPN'));

    fail = false;
    await c.run();
    expect(c.phase, SetupPhase.done);
  });

  test('on later launches a failed language pack does not block the app', () async {
    final c = SetupController(
      FakeInstaller({'vad', 'asr'}),
      packs: packs,
      isOnMobileData: () async => false,
      languagePacks: () async => throw StateError('offline'),
    );
    await c.run();

    expect(c.phase, SetupPhase.done);
  });
}
