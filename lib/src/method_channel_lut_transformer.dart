import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';

import 'lut_transformer_platform_interface.dart';
import 'transform_progress.dart';

/// An implementation of [LutTransformerPlatform] that uses method channels.
class MethodChannelLutTransformer extends LutTransformerPlatform {
  static const MethodChannel _methodChannel = MethodChannel(
    'lut_transformer/method',
  );
  static const MethodChannel _eventChannel = MethodChannel(
    'lut_transformer/event',
  );

  static bool _active = false;
  static Completer<void>? _closing;

  @override
  Future<String?> getPlatformVersion() async {
    final version = await _methodChannel.invokeMethod<String>(
      'getPlatformVersion',
    );
    return version;
  }

  @override
  Stream<TransformProgress> transformVideo(
    File input, {
    String? lutAsset,
    double? lutIntensity,
    bool flipHorizontally = false,
    int? cropSquareSize,
  }) {
    late final StreamController<TransformProgress> controller;
    final messenger = _eventChannel.binaryMessenger;
    var ownsChannel = false;
    var finished = false;

    Future<void> finish([TransformProgress? last]) async {
      if (finished) return;
      finished = true;
      if (ownsChannel) {
        final closed = Completer<void>();
        _closing = closed;
        try {
          await _eventChannel.invokeMethod<void>('cancel');
        } catch (error) {
          last ??= TransformProgress(progress: 0, error: error);
        } finally {
          messenger.setMessageHandler(_eventChannel.name, null);
          _active = false;
          _closing = null;
          closed.complete();
        }
      }
      if (last != null) controller.add(last);
      await controller.close();
    }

    Future<void> fail(Object error) =>
        finish(TransformProgress(progress: 0, error: error));

    Future<void> start() async {
      while (_closing != null) {
        await _closing!.future;
      }
      if (finished) return;
      if (_active) {
        return fail(PlatformException(code: 'TRANSFORM_IN_PROGRESS'));
      }
      ownsChannel = true;
      _active = true;
      messenger.setMessageHandler(_eventChannel.name, (message) async {
        if (finished) return null;
        try {
          if (message == null) {
            await fail(PlatformException(code: 'INCOMPLETE_TRANSFORM'));
          } else {
            final event = _decode(_eventChannel.codec.decodeEnvelope(message));
            if (event.error != null || event.outputPath != null) {
              await finish(event);
            } else {
              controller.add(event);
            }
          }
        } catch (error) {
          await fail(error);
        }
        return null;
      });

      try {
        await _eventChannel.invokeMethod<void>('listen');
        if (finished) return;
        await _methodChannel.invokeMethod<void>('transformVideo', {
          'inputPath': input.path,
          'lutAsset': lutAsset,
          'lutIntensity': lutIntensity,
          'flipHorizontally': flipHorizontally,
          'cropSquareSize': cropSquareSize,
        });
      } catch (error) {
        await fail(error);
      }
    }

    controller = StreamController.broadcast(onListen: start, onCancel: finish);
    return controller.stream;
  }

  TransformProgress _decode(Object? value) {
    if (value is! Map) throw PlatformException(code: 'UNKNOWN_EVENT_TYPE');
    final code = value['errorCode'] as String?;
    if (code != null) {
      return TransformProgress(
        progress: 0,
        error: PlatformException(
          code: code,
          message: value['errorMessage'] as String?,
          details: value['errorDetails'],
        ),
      );
    }
    final output = value['outputPath'] as String?;
    final progress = value['progress'];
    if (output != null) {
      if (output.trim().isEmpty) {
        throw PlatformException(code: 'INCOMPLETE_TRANSFORM');
      }
      return TransformProgress(progress: 1, outputPath: output);
    }
    if (progress is! num ||
        !progress.isFinite ||
        progress < 0 ||
        progress > 1) {
      throw PlatformException(code: 'INVALID_PROGRESS');
    }
    return TransformProgress(progress: progress.toDouble());
  }
}
