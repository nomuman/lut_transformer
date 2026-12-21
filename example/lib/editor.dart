import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lut_transformer/lut_transformer.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

enum Stage { idle, opening, exporting, canceling, saving }

enum Look {
  coast('夕映え', 'assets/luts/sample.cube'),
  mono('モノクロ', 'assets/luts/mono.cube'),
  original('元の色', null);

  const Look(this.label, this.asset);
  final String label;
  final String? asset;
}

class ExportPlan {
  const ExportPlan(this.look, this.intensity, this.mirror, this.side);
  final Look look;
  final double intensity;
  final bool mirror;
  final int? side;

  static const defaults = ExportPlan(Look.coast, 1, false, null);

  bool get isDefault =>
      look == defaults.look &&
      intensity == defaults.intensity &&
      mirror == defaults.mirror &&
      side == defaults.side;

  ExportPlan withLook(Look value) => ExportPlan(value, intensity, mirror, side);
  ExportPlan withMirror(bool value) => ExportPlan(look, intensity, value, side);
  ExportPlan withSide(int? value) => ExportPlan(look, intensity, mirror, value);
  ExportPlan withStrength(double value) =>
      ExportPlan(look, value, mirror, side);

  String? get asset => intensity == 0 ? null : look.asset;
}

class LocalMedia {
  Directory? _directory;
  File? _sample;

  Future<File> loadSample() async {
    final cached = _sample;
    if (cached != null && await cached.exists()) return cached;
    final bytes = await rootBundle.load('assets/videos/sample.mp4');
    final directory = _directory ??= await (await getTemporaryDirectory())
        .createTemp('lut_example_');
    final file = File('${directory.path}/coast.mp4');
    _sample = await file.writeAsBytes(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    return file;
  }

  Future<File?> recover() async {
    if (!Platform.isAndroid) return null;
    final lost = await ImagePicker().retrieveLostData();
    final files = lost.files;
    if (lost.isEmpty || files == null || files.isEmpty) return null;
    return File(files.first.path);
  }

  Future<File?> pick() async {
    final selection = await ImagePicker().pickVideo(
      source: ImageSource.gallery,
    );
    return selection == null ? null : File(selection.path);
  }

  Future<VideoPlayerController> open(File source) async {
    final controller = VideoPlayerController.file(source);
    try {
      await controller.initialize().timeout(const Duration(seconds: 30));
      if (controller.value.size.isEmpty ||
          controller.value.duration <= Duration.zero) {
        throw const FormatException('Missing video track');
      }
      return controller;
    } catch (_) {
      controller.dispose().ignore();
      rethrow;
    }
  }

  Stream<TransformProgress> export(File input, ExportPlan plan) =>
      LutTransformer.transformVideo(
        input,
        lutAsset: plan.asset,
        lutIntensity: plan.intensity,
        flipHorizontally: plan.mirror,
        cropSquareSize: plan.side,
      );

  Future<bool> save(File output) async {
    await Gal.putVideo(output.path);
    return true;
  }

  Future<void> discard(File output) async {
    try {
      await output.delete();
    } on FileSystemException {
      return;
    }
  }

  Future<void> dispose() async {
    try {
      await _directory?.delete(recursive: true);
    } on FileSystemException {
      return;
    }
  }
}

class Editor extends ChangeNotifier {
  Editor(this.media);
  final LocalMedia media;
  VideoPlayerController? _player;
  File? _source;
  bool _sample = false;
  Stage _stage = Stage.idle;
  String? _message;
  int _shortSide = 0;
  bool _closed = false;
  bool _muted = true;

  VideoPlayerController? get player => _showsOutput ? _rendered : _player;
  File? get source => _source;
  Stage get stage => _stage;
  bool get busy => _stage != Stage.idle;
  bool get isSample => _sample;
  String? get message => _message;
  bool get muted => _muted;
  int get shortSide => _shortSide;

  ({File file, ExportPlan plan})? _result;
  VideoPlayerController? _rendered;
  StreamSubscription<TransformProgress>? _subscription;
  bool _showsOutput = false;
  bool _saved = false;
  ExportPlan _plan = ExportPlan.defaults;
  double _progress = 0;
  int _run = 0;

  File? get output => _rendered == null ? null : _result?.file;
  bool get hasUnsavedExport => _result != null && !_saved;
  bool get canRestore => !busy && _result != null && _rendered == null;
  bool get showsOutput => _showsOutput;
  bool get saved => _saved;
  bool get canSave => !busy && !_saved && output != null;
  bool get mirror => _plan.mirror;
  double get progress => _progress;
  double get intensity => _plan.intensity;
  int? get side => _plan.side;
  Look get look => _plan.look;
  Size get sourceSize => _player?.value.size ?? Size.zero;
  ExportPlan get plan => _plan;

  void setLook(Look value) {
    if (_closed || busy || look == value) return;
    _changed(_plan.withLook(value));
  }

  void setMirror(bool value) {
    if (_closed || busy || mirror == value) return;
    _changed(_plan.withMirror(value));
  }

  void setSide(int? value) {
    if (_closed || busy || value == side) return;
    if (value != null && (value < 1 || value > _shortSide)) return;
    _changed(_plan.withSide(value));
  }

  void setStrength(double value) {
    if (_closed ||
        busy ||
        !value.isFinite ||
        value < 0 ||
        value > 1 ||
        intensity == value) {
      return;
    }
    _changed(_plan.withStrength(value));
  }

  bool get canReset => !busy && !_plan.isDefault;

  void reset() {
    if (_closed || !canReset) return;
    _changed(ExportPlan.defaults);
  }

  void _changed(ExportPlan next) {
    _plan = next;
    final position = player?.value.position;
    final wasRendered = _showsOutput;
    _clearOutput(keepFile: !_saved);
    if (wasRendered && position != null) unawaited(seek(position));
    _update(Stage.idle);
  }

  Future<void> restoreExport() async {
    final result = _result;
    if (_closed || !canRestore || result == null) return;
    _update(Stage.opening);
    try {
      await _player!.pause();
      if (_closed) return;
      final next = await _prepare(result.file, at: _player!.value.position);
      if (next == null) return;
      _plan = result.plan;
      _rendered = next;
      _showsOutput = true;
      _progress = 1;
      _update(Stage.idle);
    } catch (_) {
      _update(Stage.idle, '前の動画を開けませんでした。設定を確認してもう一度書き出してください。');
    }
  }

  void _clearOutput({bool keepFile = false}) {
    final oldPlayer = _rendered, oldFile = keepFile ? null : _result?.file;
    if (!keepFile) _result = null;
    _rendered = null;
    _progress = 0;
    _showsOutput = false;
    _saved = false;
    _retire(oldPlayer, oldFile).ignore();
  }

  Future<void> _retire(VideoPlayerController? preview, File? output) async {
    try {
      await preview?.dispose();
    } finally {
      if (output != null) await media.discard(output);
    }
  }

  Future<void> playPause() async {
    final active = player;
    if (_closed || busy || active == null) return;
    try {
      if (active.value.isPlaying) {
        await active.pause();
      } else {
        await active.play();
      }
    } catch (_) {
      if (active == player && !busy) {
        _update(Stage.idle, '再生できませんでした。動画を選び直してください。');
      }
    }
  }

  Future<void> seek(Duration target) async {
    final active = player;
    if (_closed || busy || active == null) return;
    try {
      await active.seekTo(target);
    } catch (_) {
      if (active == player && !busy) _update(Stage.idle, '再生位置を変更できませんでした。');
    }
  }

  Future<void> toggleSound() async {
    if (_closed || busy || player == null) return;
    final volume = _muted ? 1.0 : 0.0;
    try {
      await _player?.setVolume(volume);
      await _rendered?.setVolume(volume);
      if (!_closed) {
        _muted = volume == 0;
        notifyListeners();
      }
    } catch (_) {
      if (!busy) _update(Stage.idle, '音量を変更できませんでした。');
    }
  }

  Future<void> compare(bool after) async {
    final current = player;
    final next = after ? _rendered : _player;
    if (_closed ||
        busy ||
        _showsOutput == after ||
        current == null ||
        next == null) {
      return;
    }
    _update(Stage.opening);
    try {
      await current.pause();
      if (_closed) return;
      await next.seekTo(current.value.position);
      if (_closed) return;
      _showsOutput = after;
      _update(Stage.idle);
    } catch (_) {
      _update(Stage.idle, '映像を切り替えられませんでした。もう一度お試しください。');
    }
  }

  Future<void> export() async {
    final input = _source;
    if (_closed || busy || input == null || output != null) return;
    final run = ++_run;
    final options = plan;
    _progress = 0;
    _update(Stage.exporting);
    try {
      await _player?.pause();
      if (!_active(run)) return;
      _subscription = media
          .export(input, options)
          .listen(
            (event) {
              if (!_active(run)) return;
              final path = event.outputPath;
              if (event.error != null) {
                _failed(run);
              } else if (path != null) {
                if (path.trim().isEmpty || path == input.path) {
                  _failed(run);
                } else {
                  unawaited(_finish(run, File(path)));
                }
              } else if (event.progress.isFinite &&
                  event.progress > _progress) {
                _progress = event.progress.clamp(0, 1);
                notifyListeners();
              }
            },
            onError: (Object _) => _failed(run),
            onDone: () => _failed(run),
          );
    } catch (_) {
      _failed(run);
    }
  }

  bool _active(int run) => !_closed && _run == run && _stage == Stage.exporting;

  void _failed(int run) {
    if (!_active(run)) return;
    _subscription?.cancel().ignore();
    _subscription = null;
    _update(Stage.idle, '書き出せませんでした。サイズを小さくするか、別の動画を選んでください。');
  }

  Future<void> _finish(int run, File file) async {
    if (!_active(run)) return;
    _progress = 1;
    _update(Stage.opening);
    final subscription = _subscription;
    _subscription = null;
    try {
      await subscription?.cancel();
      if (_closed) {
        await media.discard(file);
        return;
      }
      final next = await _prepare(file, at: _player!.value.position);
      if (next == null) {
        await media.discard(file);
        return;
      }
      final previous = _result?.file;
      _rendered = next;
      _result = (file: file, plan: plan);
      if (previous != null && previous.path != file.path) {
        media.discard(previous).ignore();
      }
      _showsOutput = true;
      _update(Stage.idle);
    } catch (_) {
      await media.discard(file);
      _update(Stage.idle, '書き出した動画を再生できませんでした。もう一度お試しください。');
    }
  }

  Future<void> cancel() async {
    if (!_active(_run)) return;
    _run++;
    _update(Stage.canceling);
    final subscription = _subscription;
    _subscription = null;
    try {
      await subscription?.cancel();
      _update(Stage.idle, '書き出しを中止しました。');
    } catch (_) {
      _update(Stage.idle, '中止を確認できませんでした。少し待ってからやり直してください。');
    }
  }

  Future<void> save() async {
    if (_closed || !canSave) return;
    final file = output!;
    _update(Stage.saving);
    const retry = '保存できませんでした。時間をおいてもう一度お試しください。';
    String? message;
    try {
      await player?.pause();
      if (_closed) return;
      _saved = await media.save(file);
      if (!_saved) message = retry;
    } on GalException catch (error) {
      message = switch (error.type) {
        GalExceptionType.permissionDenied =>
          '端末の設定で保存を許可してください。アプリが終了した場合は、もう一度書き出してください。',
        GalExceptionType.notEnoughSpace =>
          '空き容量が足りません。端末に空きを作ってからもう一度保存してください。',
        GalExceptionType.notSupportedFormat =>
          'この端末で保存できない動画形式です。別の動画を選んでください。',
        GalExceptionType.unexpected => retry,
      };
    } catch (_) {
      message = retry;
    } finally {
      if (_closed) {
        await media.discard(file);
      } else {
        _update(Stage.idle, message);
      }
    }
  }

  void _update(Stage stage, [String? message]) {
    if (_closed) return;
    _stage = stage;
    _message = message;
    notifyListeners();
  }

  Future<void> start() async {
    if (_closed || busy || _source != null) return;
    _update(Stage.opening);
    try {
      final recovered = await media.recover();
      if (recovered != null && !_closed) {
        await _replaceSource(recovered, false);
        return;
      }
    } catch (_) {
      if (_closed) return;
    }
    await _select(media.loadSample, true);
  }

  Future<void> sample() async {
    if (!_closed && !busy) await _select(media.loadSample, true);
  }

  Future<void> pick() async {
    if (!_closed && !busy) await _select(media.pick, false);
  }

  Future<void> _select(Future<File?> Function() choose, bool sample) async {
    _update(Stage.opening);
    try {
      await player?.pause();
      if (_closed) return;
      final video = await choose();
      if (_closed) {
        if (sample) await media.dispose();
        return;
      }
      if (video != null) {
        await _replaceSource(video, sample);
      } else {
        _update(Stage.idle);
      }
    } catch (_) {
      _update(Stage.idle, '動画を開けませんでした。別の動画を選んでください。');
    }
  }

  Future<void> _replaceSource(File file, bool sample) async {
    final previous = _player;
    final next = await _prepare(file);
    if (next == null) return;
    _clearOutput();
    _plan = ExportPlan.defaults;
    _player = next;
    _source = file;
    _sample = sample;
    final size = next.value.size;
    _shortSide = math.min(size.width, size.height).round();
    _update(Stage.idle);
    previous?.dispose().ignore();
  }

  Future<VideoPlayerController?> _prepare(
    File file, {
    Duration at = Duration.zero,
  }) async {
    final next = await media.open(file);
    try {
      if (!_closed) {
        await next.setVolume(_muted ? 0 : 1);
        if (at > Duration.zero && at < next.value.duration) {
          await next.seekTo(at);
        }
      }
    } catch (_) {
      await next.dispose();
      rethrow;
    }
    if (!_closed) return next;
    await next.dispose();
    return null;
  }

  @override
  void dispose() {
    _closed = true;
    _release().ignore();
    super.dispose();
  }

  Future<void> _release() async {
    try {
      await Future.wait([
        if (_subscription != null) _subscription!.cancel(),
        if (_player != null) _player!.dispose(),
        _retire(_rendered, _stage == Stage.saving ? null : _result?.file),
      ]);
    } finally {
      await media.dispose();
    }
  }
}
