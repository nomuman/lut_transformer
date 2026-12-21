import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gal/gal.dart';
import 'package:lut_transformer/lut_transformer.dart';
import 'package:lut_transformer_example/editor.dart';
import 'package:video_player/video_player.dart';

class TestPlayer extends VideoPlayerController {
  TestPlayer(super.source) : super.file() {
    value = const VideoPlayerValue(
      duration: Duration(seconds: 8),
      size: Size(960, 540),
      isInitialized: true,
    );
  }
  bool closed = false;
  @override
  Future<void> pause() async {
    value = value.copyWith(isPlaying: false);
  }

  @override
  Future<void> play() async {
    value = value.copyWith(isPlaying: true);
  }

  @override
  Future<void> seekTo(Duration position) async {
    value = value.copyWith(position: position);
  }

  @override
  Future<void> setVolume(double volume) async {
    value = value.copyWith(volume: volume);
  }

  @override
  Future<void> dispose() async {
    closed = true;
    await super.dispose();
  }
}

class TestMedia extends LocalMedia {
  Object? saveError;
  bool failCancel = false;
  bool disposed = false;
  Completer<bool>? delayedSave;
  final plans = <ExportPlan>[];
  final removed = <File>[];
  final saved = <File>[];
  late StreamController<TransformProgress> events;
  bool canceled = false;
  bool saveOk = true;
  @override
  Stream<TransformProgress> export(File input, ExportPlan plan) {
    plans.add(plan);
    canceled = false;
    events = StreamController<TransformProgress>(
      onCancel: () async {
        canceled = true;
        if (failCancel) throw Exception('cancel failed');
      },
    );
    return events.stream;
  }

  @override
  Future<bool> save(File file) async {
    saved.add(file);
    if (saveError != null) throw saveError!;
    return delayedSave?.future ?? Future.value(saveOk);
  }

  final sample = File('demo.mp4');
  final personal = File('private/trip.mp4');
  File? choice;
  bool cannotOpen = false;
  int selections = 0;
  final players = <TestPlayer>[];
  @override
  Future<File> loadSample() async => sample;
  @override
  Future<File?> recover() async => null;
  @override
  Future<File?> pick() async {
    selections++;
    return choice;
  }

  @override
  Future<VideoPlayerController> open(File source) async {
    if (cannotOpen) throw Exception(source.path);
    final player = TestPlayer(source);
    players.add(player);
    return player;
  }

  @override
  Future<void> discard(File output) async {
    removed.add(output);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

void main() {
  late TestMedia media;
  late Editor editor;
  setUp(() async {
    media = TestMedia();
    editor = Editor(media);
    await editor.start();
  });
  tearDown(() => editor.dispose());

  test('open on the bundled clip, muted and paused, with no photo access', () {
    expect(editor.isSample, isTrue);
    expect(media.selections, 0);
    expect(editor.source, media.sample);
    expect(editor.player?.value.isPlaying, isFalse);
    expect(editor.player?.value.volume, 0);
    expect(editor.shortSide, 540);
  });

  test(
    'cancel or fail to open a replacement without losing the current player or showing a private path',
    () async {
      final original = editor.player!;
      await editor.pick();
      expect(editor.player, same(original));
      media.choice = media.personal;
      media.cannotOpen = true;
      await editor.pick();
      expect(editor.source, media.sample);
      expect(editor.player, same(original));
      expect(editor.message, isNotNull);
      expect(editor.message, isNot(contains('trip.mp4')));
      media.cannotOpen = false;
      await editor.pick();
      expect(editor.source, media.personal);
      expect(editor.isSample, isFalse);
      expect(editor.message, isNull);
      expect(media.players.first.closed, isTrue);
    },
  );

  test(
    'lock the selected settings, report progress and compare at the same time',
    () async {
      editor.setLook(Look.mono);
      editor.setStrength(.35);
      editor.setMirror(true);
      editor.setSide(320);
      await editor.player!.seekTo(const Duration(seconds: 2));
      await editor.export();
      editor.setStrength(1);
      await editor.export();
      await editor.pick();
      expect(media.selections, 0);
      final plan = media.plans.single;
      expect(plan.mirror, isTrue);
      expect(plan.look, Look.mono);
      expect(plan.intensity, .35);
      expect(plan.side, 320);
      media.events.add(TransformProgress(progress: .5));
      await Future<void>.delayed(Duration.zero);
      expect(editor.progress, .5);
      media.events.add(
        TransformProgress(progress: 1, outputPath: 'render.mp4'),
      );
      await media.events.close();
      await Future<void>.delayed(Duration.zero);
      expect(editor.output?.path, 'render.mp4');
      expect(editor.showsOutput, isTrue);
      expect(editor.player!.value.position, const Duration(seconds: 2));
      await editor.pick();
      expect(editor.output?.path, 'render.mp4');
      await editor.compare(false);
      expect(editor.showsOutput, isFalse);
      expect(editor.player!.value.position, const Duration(seconds: 2));
      await editor.compare(true);
      expect(editor.showsOutput, isTrue);
    },
  );

  test(
    'save is explicit, retryable, and tied to the current export settings',
    () async {
      await editor.export();
      media.events.add(TransformProgress(progress: 1, outputPath: 'ready.mp4'));
      await media.events.close();
      await Future<void>.delayed(Duration.zero);
      expect(media.saved, isEmpty);
      media.saveOk = false;
      await editor.save();
      expect(editor.saved, isFalse);
      media.saveOk = true;
      await editor.save();
      await editor.save();
      expect(media.saved.map((f) => f.path), ['ready.mp4', 'ready.mp4']);
      expect(editor.saved, isTrue);
      editor.setLook(Look.original);
      expect(editor.canSave, isFalse);
      expect(editor.showsOutput, isFalse);
      await editor.save();
      expect(media.saved.length, 2);
      await editor.export();
      expect(media.plans.last.asset, isNull);
      await editor.cancel();
      expect(media.canceled, isTrue);
      expect(editor.busy, isFalse);
    },
  );

  test(
    'fail safely when the stream closes, throws, or provides a native error',
    () async {
      for (final kind in ['empty', 'event', 'stream', 'same']) {
        await editor.export();
        if (kind == 'event') {
          media.events.add(
            TransformProgress(progress: 0, error: 'private/path'),
          );
        }
        if (kind == 'stream') media.events.addError(Exception('private/path'));
        if (kind == 'same') {
          media.events.add(
            TransformProgress(progress: 1, outputPath: media.sample.path),
          );
        }
        await media.events.close();
        await Future<void>.delayed(Duration.zero);
        expect(editor.busy, isFalse);
        expect(editor.message, isNotNull);
        expect(editor.message, isNot(contains('private')));
        expect(editor.output, isNull);
        expect(editor.source, media.sample);
      }
    },
  );

  test(
    'a failed native cancellation still releases the player and temporary files on close',
    () async {
      final media = TestMedia()..failCancel = true;
      final view = Editor(media);
      await view.start();
      await view.export();
      view.dispose();
      await Future<void>.delayed(Duration.zero);
      expect(media.canceled, isTrue);
      expect(media.players.single.closed, isTrue);
      expect(media.disposed, isTrue);
    },
  );

  test(
    'defer cleanup while saving and discard only the rendered file once',
    () async {
      final media = TestMedia()..delayedSave = Completer<bool>();
      final view = Editor(media);
      await view.start();
      media.choice = media.personal;
      await view.pick();
      await view.export();
      media.events.add(
        TransformProgress(progress: 1, outputPath: 'saving.mp4'),
      );
      await media.events.close();
      await Future<void>.delayed(Duration.zero);
      final task = view.save();
      await Future<void>.delayed(Duration.zero);
      expect(view.stage, Stage.saving);
      await view.save();
      view.dispose();
      await Future<void>.delayed(Duration.zero);
      expect(media.removed, isEmpty);
      expect(media.saved.length, 1);
      media.delayedSave!.complete(true);
      await task;
      expect(media.removed.single.path, 'saving.mp4');
      expect(media.players.every((p) => p.closed), isTrue);
    },
  );

  test(
    'keep the export after denial, low storage or an unsupported format and explain what to do',
    () async {
      await editor.export();
      media.events.add(
        TransformProgress(progress: 1, outputPath: 'still-here.mp4'),
      );
      await media.events.close();
      await Future<void>.delayed(Duration.zero);
      for (final (type, hint) in [
        (GalExceptionType.permissionDenied, '設定'),
        (GalExceptionType.notEnoughSpace, '空き容量'),
        (GalExceptionType.notSupportedFormat, '形式'),
      ]) {
        media.saveError = GalException(
          type: type,
          platformException: PlatformException(
            code: type.code,
            message: 'personal/clip.mp4',
          ),
          stackTrace: StackTrace.current,
        );
        await editor.save();
        expect(editor.message, contains(hint));
        expect(editor.message, isNot(contains('personal')));
        expect(editor.canSave, isTrue);
        expect(media.removed, isEmpty);
      }
      media.saveError = null;
      await editor.save();
      expect(editor.saved, isTrue);
      expect(media.plans.length, 1);
    },
  );

  test(
    'restore unsaved settings after a canceled re-export without saving the wrong file',
    () async {
      editor.setLook(Look.mono);
      editor.setStrength(.6);
      editor.setSide(320);
      editor.setMirror(true);
      await editor.export();
      media.events.add(TransformProgress(progress: 1, outputPath: 'kept.mp4'));
      await media.events.close();
      await Future<void>.delayed(Duration.zero);
      editor.reset();
      editor.setStrength(.3);
      expect(editor.canRestore, isTrue);
      expect(editor.canSave, isFalse);
      expect(editor.output, isNull);
      await editor.save();
      expect(media.saved, isEmpty);
      expect(media.removed, isEmpty);
      await editor.export();
      await editor.cancel();
      await editor.seek(const Duration(seconds: 2));
      await editor.restoreExport();
      expect(editor.canRestore, isFalse);
      expect(editor.showsOutput, isTrue);
      expect(editor.player!.value.position, const Duration(seconds: 2));
      expect(editor.look, Look.mono);
      expect(editor.mirror, isTrue);
      expect(editor.side, 320);
      expect(editor.intensity, .6);
      await editor.save();
      expect(media.saved.single.path, 'kept.mp4');
    },
  );

  test(
    'retire a recoverable file after a successful replacement or a different clip',
    () async {
      for (final name in ['old.mp4', 'current.mp4']) {
        await editor.export();
        media.events.add(TransformProgress(progress: 1, outputPath: name));
        await media.events.close();
        await Future<void>.delayed(Duration.zero);
        editor.setMirror(!editor.mirror);
      }
      expect(media.removed.single.path, 'old.mp4');
      media.choice = media.personal;
      media.cannotOpen = true;
      await editor.pick();
      expect(editor.canRestore, isTrue);
      media.cannotOpen = false;
      await editor.pick();
      expect(editor.canRestore, isFalse);
      expect(editor.source, media.personal);
      await Future<void>.delayed(Duration.zero);
      expect(media.removed.map((file) => file.path), [
        'old.mp4',
        'current.mp4',
      ]);
    },
  );

  test('reset on default settings keeps an unsaved export available', () async {
    await editor.export();
    media.events.add(TransformProgress(progress: 1, outputPath: 'keep.mp4'));
    await media.events.close();
    await Future<void>.delayed(Duration.zero);
    editor.reset();
    expect(editor.canSave, isTrue);
    expect(editor.output?.path, 'keep.mp4');
    expect(media.removed, isEmpty);
    editor.setMirror(true);
    editor.reset();
    expect(editor.mirror, isFalse);
    expect(editor.canSave, isFalse);
  });
}
