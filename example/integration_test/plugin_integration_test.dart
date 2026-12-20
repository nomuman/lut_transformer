import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lut_transformer/lut_transformer.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('reports a platform version', (tester) async {
    expect(await LutTransformer.getPlatformVersion(), isNotEmpty);
  });

  group('native video export', () {
    late Directory temp;
    late File input;

    setUp(() async {
      temp = await (await getTemporaryDirectory()).createTemp('lut_test_');
      final bytes = await rootBundle.load('assets/videos/sample.mp4');
      input = await File('${temp.path}/source.mp4').writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
    });

    tearDown(() => temp.delete(recursive: true));

    const lut = 'assets/luts/sample.cube';
    for (final (asset, mirror, strength) in [
      (lut, false, 1.0),
      (null, false, 1.0),
      (lut, true, 0.35),
      ('assets/luts/mono.cube', false, 1.0),
    ]) {
      testWidgets('square output with lut=$asset mirror=$mirror', (
        tester,
      ) async {
        final events = await LutTransformer.transformVideo(
          input,
          lutAsset: asset,
          flipHorizontally: mirror,
          lutIntensity: strength,
          cropSquareSize: 320,
        ).timeout(const Duration(minutes: 2)).toList();
        expect(events.map((e) => e.error), everyElement(isNull));
        expect(events.first.progress, 0);
        expect(events.last.progress, 1);
        final output = File(
          events.singleWhere((e) => e.outputPath != null).outputPath!,
        );
        addTearDown(() => output.delete());
        expect(await output.length(), greaterThan(0));
        final player = VideoPlayerController.file(output);
        addTearDown(player.dispose);
        await player.initialize();
        expect(player.value.size.width, 320);
        expect(player.value.size.height, 320);
        expect(player.value.duration.inMilliseconds, closeTo(8000, 300));
        final progress = events.map((event) => event.progress).toList();
        expect(progress, orderedEquals(progress.toList()..sort()));
      });
    }

    testWidgets('stop the first job and export the same source again', (
      tester,
    ) async {
      final first = await LutTransformer.transformVideo(
        input,
        lutAsset: lut,
      ).first.timeout(const Duration(seconds: 30));
      expect(first.error, isNull);
      expect(first.outputPath, isNull);
      expect(first.progress, 0);
      final events = await LutTransformer.transformVideo(
        input,
        cropSquareSize: 320,
      ).timeout(const Duration(minutes: 2)).toList();
      expect(events.map((event) => event.error), everyElement(isNull));
      final output = File(events.last.outputPath!);
      addTearDown(() => output.delete());
      expect(await output.length(), greaterThan(0));
      expect(await input.exists(), isTrue);
    });

    testWidgets('a missing LUT does not produce an unfiltered video', (
      tester,
    ) async {
      final events = await LutTransformer.transformVideo(
        input,
        lutAsset: 'assets/luts/nonexistent.cube',
      ).timeout(const Duration(minutes: 1)).toList();
      expect(events.last.error, isA<PlatformException>());
      expect(events.map((event) => event.outputPath), everyElement(isNull));
    });
  });
}
