import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gal/gal.dart';
import 'package:lut_transformer/lut_transformer.dart';
import 'package:lut_transformer_example/main.dart';
import 'editor_test.dart' show TestMedia;

void main() {
  testWidgets('uses LINE Seed JP for copy and export controls', (tester) async {
    await tester.pumpWidget(LutExample(media: TestMedia()));
    await tester.pumpAndSettle();

    final theme = Theme.of(tester.element(find.byType(Scaffold)));
    expect(theme.textTheme.bodyMedium!.fontFamily, 'LINE Seed JP');
    expect(theme.textTheme.labelLarge!.fontFamily, 'LINE Seed JP');
    final action = theme.filledButtonTheme.style!.textStyle!.resolve({});
    expect(action!.fontFamily, 'LINE Seed JP');
  });

  testWidgets('keep the last export until the user confirms replacement', (
    tester,
  ) async {
    final media = TestMedia();
    await tester.pumpWidget(LutExample(media: media));
    await tester.pumpAndSettle();

    Future<void> tap(String text) async {
      final target = find.text(text).last;
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('正方形で書き出す'));
    await tester.pump();
    media.events.add(TransformProgress(progress: 1, outputPath: 'first.mp4'));
    await tester.pumpAndSettle();
    await tap('変換前');
    expect(find.text('変換後を写真に保存'), findsOneWidget);
    await tap('動画を選ぶ');
    expect(media.selections, 0);
    await tap('戻る');
    expect(media.removed, isEmpty);
    await tap('モノクロ');
    await tap('正方形で書き出す');
    expect(media.plans, hasLength(1));
    await tap('戻る');
    await tap('前の書き出しに戻る');
    await tap('変換前');
    await tap('変換後を写真に保存');
    expect(media.saved.single.path, 'first.mp4');
    await tap('動画を選ぶ');
    expect(media.selections, 1);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('only replace the temporary export after success', (
    tester,
  ) async {
    final media = TestMedia();
    await tester.pumpWidget(LutExample(media: media));
    await tester.pumpAndSettle();
    await tester.tap(find.text('正方形で書き出す'));
    await tester.pump();
    media.events.add(TransformProgress(progress: 1, outputPath: 'first.mp4'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('元の色'));
    await tester.tap(find.text('元の色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('正方形で書き出す'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('書き出す'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(media.plans, hasLength(2));
    expect(media.removed, isEmpty);
    await tester.tap(find.text('中止'));
    await tester.pumpAndSettle();
    expect(find.text('前の書き出しに戻る'), findsOneWidget);
    expect(media.removed, isEmpty);
  });

  testWidgets('change strength on a small phone without scrolling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(LutExample(media: TestMedia()));
    await tester.pumpAndSettle();
    final slider = find.byType(Slider).last;
    final movie = tester.getCenter(find.byTooltip('再生'));
    expect(slider.hitTestable(), findsOneWidget);
    await tester.tap(slider);
    await tester.pumpAndSettle();
    expect(find.text('50%'), findsOneWidget);
    expect(tester.getCenter(find.byTooltip('再生')), movie);
    await tester.tap(find.byTooltip('初期設定に戻す'));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    expect(tester.getCenter(find.byTooltip('再生')), movie);
  });

  testWidgets('scrolling controls in landscape keeps the movie visible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(LutExample(media: TestMedia()));
    await tester.pumpAndSettle();
    final play = find.byTooltip('再生');
    final originalPosition = tester.getCenter(play);
    await tester.ensureVisible(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    expect(tester.getCenter(play), originalPosition);
    await tester.tap(play);
    await tester.pumpAndSettle();
    expect(find.byTooltip('一時停止'), findsOneWidget);
  });

  testWidgets('retry a denied save without losing the result at large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(760, 320);
    tester.view.devicePixelRatio = 1;
    tester.binding.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(
      tester.binding.platformDispatcher.clearTextScaleFactorTestValue,
    );
    final media = TestMedia()
      ..saveError = GalException(
        type: GalExceptionType.permissionDenied,
        platformException: PlatformException(code: 'denied'),
        stackTrace: StackTrace.current,
      );
    await tester.pumpWidget(LutExample(media: media));
    await tester.pumpAndSettle();
    await tester.tap(find.text('正方形で書き出す'));
    await tester.pump();
    media.events.add(TransformProgress(progress: 1, outputPath: 'result.mp4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('写真に保存'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('設定で保存を許可'), findsOneWidget);
    media.saveError = null;
    await tester.tap(find.text('写真に保存'));
    await tester.pumpAndSettle();
    expect(find.text('保存済み'), findsOneWidget);
    expect(media.plans, hasLength(1));
    expect(media.saved.last.path, 'result.mp4');
  });

  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(320, 568), 2.0),
    (const Size(360, 640), 1.3),
    (const Size(390, 844), 1.0),
    (const Size(568, 320), 2.0),
    (const Size(844, 390), 1.6),
    (const Size(740, 360), 1.0),
    (const Size(760, 360), 2.0),
    (const Size(390, 844), 1.7),
    (const Size(844, 390), 1.0),
    (const Size(1024, 768), 1.2),
  ]) {
    testWidgets('preview, change, export and save $size at $scale', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.binding.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(
        tester.binding.platformDispatcher.clearTextScaleFactorTestValue,
      );
      final media = TestMedia();
      await tester.pumpWidget(LutExample(media: media));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('demo.mp4'), findsNothing);
      expect(media.selections, 0);
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tap(find.byTooltip('再生'));
      expect(media.players.single.value.isPlaying, isTrue);
      await tap(find.byTooltip('一時停止'));
      await tap(find.byTooltip('音を出す'));
      expect(media.players.single.value.volume, 1);
      await tap(find.byType(DropdownButton<int>));
      await tap(find.text('320 × 320 px').last);
      await tap(find.text('モノクロ'));
      await tap(find.byType(Switch));
      await tester.tap(find.text('正方形で書き出す'));
      await tester.pump();
      expect(media.plans.single.mirror, isTrue);
      expect(media.plans.single.side, 320);
      expect(media.plans.single.asset, 'assets/luts/mono.cube');
      expect(find.text('中止'), findsOneWidget);
      media.events.add(TransformProgress(progress: .45));
      await tester.pump();
      expect(find.textContaining('45%'), findsOneWidget);
      await tap(find.text('中止'));
      expect(media.canceled, isTrue);
      expect(find.text('正方形で書き出す'), findsOneWidget);
      await tester.tap(find.text('正方形で書き出す'));
      await tester.pump();
      media.events.add(
        TransformProgress(progress: 1, outputPath: 'render.mp4'),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tap(find.text('変換前'));
      await tap(find.text('変換後'));
      await tap(find.byType(Switch));
      expect(find.text('写真に保存'), findsNothing);
      await tap(find.text('前の書き出しに戻る'));
      expect(media.plans, hasLength(2));
      expect(media.saved, isEmpty);
      await tap(find.text('写真に保存'));
      expect(media.saved.single.path, 'render.mp4');
      expect(find.text('保存済み'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      media.choice = media.personal;
      media.cannotOpen = true;
      await tap(find.byIcon(Icons.video_library_outlined));
      expect(find.textContaining('動画を開けませんでした'), findsOneWidget);
      expect(find.textContaining('trip.mp4'), findsNothing);
      expect(find.text('保存済み'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
