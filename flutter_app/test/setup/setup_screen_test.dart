import 'dart:async';

import 'package:arislushai/core/models/model_catalog.dart';
import 'package:arislushai/core/models/model_downloader.dart';
import 'package:arislushai/core/theme/app_theme.dart';
import 'package:arislushai/features/setup/setup_controller.dart';
import 'package:arislushai/features/setup/setup_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Reports half the pack, then hangs until [release] completes.
class HalfwayInstaller implements PackInstaller {
  final release = Completer<void>();

  @override
  bool isInstalled(ModelPack p) => false;

  @override
  Future<void> ensure(ModelPack p, {void Function(DownloadProgress)? onProgress, bool Function()? cancelled}) {
    onProgress?.call(DownloadProgress(packId: p.id, received: p.bytes ~/ 2, total: p.bytes, bytesPerSecond: 5e6));
    return release.future;
  }
}

void main() {
  testWidgets('progress bar fill is visible and matches the fraction', (tester) async {
    final installer = HalfwayInstaller();
    final pack = ModelPack(
      id: 'asr',
      title: 'Speech',
      revision: 'r',
      files: [ModelFile(name: 'f', url: Uri.parse('http://x/f'), bytes: 200000000, sha256: '0' * 64)],
    );
    final controller = SetupController(installer, packs: [pack], isOnMobileData: () async => false);
    unawaited(controller.run());
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(390, 844), disableAnimations: true),
          child: AppTheme.standard(
            brightness: Brightness.light,
            child: SetupScreen(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();

    final track = tester.getSize(find.byKey(const Key('setup-progress-track')));
    final fill = tester.getSize(find.byKey(const Key('setup-progress-fill')));
    expect(fill.height, track.height);
    expect(fill.height, greaterThan(0));
    expect(fill.width, closeTo(track.width * 0.5, 1));
    expect(find.text('50%'), findsOneWidget);

    installer.release.complete();
    controller.dispose();
  });
}
