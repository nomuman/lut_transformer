## Unreleased

* Update the Kotlin Gradle plugin to 2.4.21 for the [build cache fix](https://github.com/advisories/GHSA-r937-wjx7-w2jp). The example checks the SHA-256 of its Gradle 8.14.9 download.
* Preview both bundled LUTs while adjusting strength on supported devices. Keep the previous export until its replacement succeeds.
* Update Media3 to 1.9.4 and keep compileSdk 35.
* Keep each export's end marker on its own stream. A second export can now start after completion or cancellation.
* Support Swift Package Manager and CocoaPods from the same Swift sources.
* Open the example on an eight-second clip. Compare matching frames, change the crop size or color, and save only when requested. The example uses Flutter 3.44 or later and targets iOS 15 or later.
* Subscribe before starting a transform and surface start failures through `TransformProgress.error`.
* Report Media3 progress when available. The app now owns permissions for accessing its input file.
* Fix iOS color strength, square resizing and missing LUT errors.
* Reject malformed cubes on both platforms and stop active exports when the last listener cancels.

## 1.2.1

* Updated Android Media3 dependencies to 1.9.2.
* Fixed Android video transformation crashes caused by the removed `EditedMediaItemSequence(List)` constructor.

## 1.2.0

* Added iOS support.
    * The plugin now supports applying 3D LUT (.cube) filters to videos on the iOS platform.
    * Implemented native iOS code (`LutTransformerPlugin.swift`, `VideoTransformer.swift`) to handle video transformation.
    * Updated `lut_transformer.podspec` for iOS configuration.

## 1.1.0

* Added `lutIntensity` parameter to `transformVideo` method.
    * This allows adjusting the strength of the LUT effect from 0.0 (no effect) to 1.0 (full effect).
    * If `lutAsset` is provided and `lutIntensity` is null, it defaults to 1.0.
* Updated Android native code (`CubeParser.kt`, `VideoTransformer.kt`, `LutTransformerPlugin.kt`) to support LUT intensity.
* Updated Dart code (`lut_transformer.dart`) to include the `lutIntensity` parameter.
* Updated `README.md` to document the new `lutIntensity` feature.

## 1.0.4

* Modified `transformVideo` method:
    * Added `cropSquareSize` parameter to specify the size of the square to crop the video to.

## 1.0.3

* Improved video cropping:
    * The 1:1 aspect ratio crop now centers based on the video's shorter dimension, ensuring a more visually appealing centered square crop.

## 1.0.2

* Modified `transformVideo` method:
    * Added `flipHorizontally` parameter to flip the video horizontally. Defaults to `false`.

## 1.0.1

* Modified `transformVideo` method:
    * The `lutAsset` parameter is now nullable.
    * If `lutAsset` is null, the video will only be cropped to a square.
* Updated tests to cover the case where `lutAsset` is null.

## 1.0.0

* Initial release of the `lut_transformer` plugin.
* Supports applying 3D LUT (.cube) filters to videos on the Android platform.
* Features include:
    * Video transformation with LUT application.
    * 1:1 aspect ratio cropping during transformation.
    * Progress reporting for the transformation process.
* Includes an example application demonstrating plugin usage.
* Added integration tests for `getPlatformVersion` and `transformVideo`.
* Added unit tests for Android native code (CubeParser, LutTransformerPlugin).
