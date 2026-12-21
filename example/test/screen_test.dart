import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lut_transformer/lut_transformer.dart';
import 'package:lut_transformer_example/main.dart';
import 'editor_test.dart' show TestMedia;

void main() {
  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(320, 568), 2.0),
    (const Size(360, 640), 1.3),
    (const Size(390, 844), 1.0),
    (const Size(568, 320), 2.0),
    (const Size(844, 390), 1.6),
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
