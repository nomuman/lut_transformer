import 'dart:io';
import 'dart:async';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'transform_progress.dart';
import 'method_channel_lut_transformer.dart';

abstract class LutTransformerPlatform extends PlatformInterface {
  LutTransformerPlatform() : super(token: _token);

  static final Object _token = Object();

  static LutTransformerPlatform _instance = MethodChannelLutTransformer();

  static LutTransformerPlatform get instance => _instance;

  /// Register a platform implementation that extends [LutTransformerPlatform].
  static set instance(LutTransformerPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<String?> getPlatformVersion();

  Stream<TransformProgress> transformVideo(
    File input, {
    String? lutAsset,
    double? lutIntensity,
    bool flipHorizontally = false,
    int? cropSquareSize,
  });
}
