import 'dart:async';
import 'dart:io';

import 'src/transform_progress.dart';
import 'src/lut_transformer_platform_interface.dart';

export 'src/transform_progress.dart';

/// Applies color and framing changes to local videos.
class LutTransformer {
  static LutTransformerPlatform get _platform =>
      LutTransformerPlatform.instance;

  /// Retrieves the platform version.
  ///
  /// This method is primarily for testing and example purposes.
  static Future<String?> getPlatformVersion() {
    return _platform.getPlatformVersion();
  }

  /// Center-crops [input] to a square and optionally applies a .cube [lutAsset].
  ///
  /// [cropSquareSize] is the output side in pixels. It defaults to the shorter
  /// side of the source. [lutIntensity] ranges from 0 (original) to 1 (default).
  /// [flipHorizontally] mirrors the result.
  ///
  /// The first listener starts the export. Only one export may run at a time.
  /// Check [TransformProgress.outputPath] or [TransformProgress.error] for the
  /// terminal event. An invalid parameter throws [ArgumentError] immediately.
  static Stream<TransformProgress> transformVideo(
    File input, {
    String? lutAsset,
    double? lutIntensity,
    bool flipHorizontally = false,
    int? cropSquareSize,
  }) {
    if (input.path.trim().isEmpty) {
      throw ArgumentError.value(input.path, 'input', 'A file path is required');
    }
    if (lutAsset != null && lutAsset.trim().isEmpty) {
      throw ArgumentError.value(
        lutAsset,
        'lutAsset',
        'An asset path is required',
      );
    }
    if (lutIntensity != null &&
        (!lutIntensity.isFinite || lutIntensity < 0 || lutIntensity > 1)) {
      throw ArgumentError.value(
        lutIntensity,
        'lutIntensity',
        'Expected a value from 0 to 1',
      );
    }
    if (cropSquareSize != null &&
        (cropSquareSize <= 0 || cropSquareSize > 0x7fffffff)) {
      throw ArgumentError.value(
        cropSquareSize,
        'cropSquareSize',
        'Expected a positive 32-bit integer',
      );
    }

    return _platform.transformVideo(
      input,
      lutAsset: lutAsset,
      lutIntensity: lutIntensity,
      flipHorizontally: flipHorizontally,
      cropSquareSize: cropSquareSize,
    );
  }
}
