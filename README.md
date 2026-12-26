# lut_transformer

動画の中央を正方形に切り抜き、MP4に書き出すFlutterプラグインです。3D LUT（`.cube`）で色を変えられます。

**[一色だけ残す実験室を保存 / Download the colour lab](https://github.com/nomuman/lut_transformer/raw/refs/heads/main/tools/keep-color.html)**

Open the downloaded HTML in a browser. Tap the red train. Keep only its red, or mute just that red and see what stands out. Save either look as a 3D LUT. Works offline with your own stills. No Flutter setup needed.

保存したHTMLをブラウザで開き、列車の赤を選びます。「この色だけ白黒に」で、今度は赤以外に目が向くか試せます。似た色にまとめて効くので、同じ赤の車と看板を別々に指定することはできません。端末内で作った `keep.cube` を下の `sample.cube` と置き換えて使えます。書き出すのは色の対応表だけです。

1920 × 1080 の動画に `cropSquareSize: 720` を指定すると、中央の 1080 × 1080 が 720 × 720 になります。元の動画は残ります。

[8秒のサンプル](example/README.md)で色の強さや左右反転を試し、同じ場面で変換前後を見比べられます。

<p>
  <img src="example/screenshots/frame.png" width="245" alt="白枠で切り抜き範囲を確認">
  <img src="example/screenshots/mono.png" width="245" alt="書き出したモノクロ映像">
</p>

## 導入

Flutter 3.32 以上、Dart 3.8 以上 4.0 未満を使います。Android は minSdk 24、compileSdk 35、Media3 1.9.4 です。iOS は AVFoundation と Core Image を使い、Swift Package Manager と CocoaPods に対応しています。Web とデスクトップには対応していません。

アプリの `pubspec.yaml` に以下を追加し、`flutter pub get` を実行します。この例では `assets/luts/sample.cube` をアプリ側に置きます。[サンプルの LUT](example/assets/luts/sample.cube) も使えます。

```yaml
dependencies:
  lut_transformer:
    git:
      url: https://github.com/nomuman/lut_transformer.git

flutter:
  assets:
    - assets/luts/sample.cube
```

## 変換する

```dart
import 'dart:io';
import 'package:lut_transformer/lut_transformer.dart';

Future<File> exportSquare(File input) async {
  final events = LutTransformer.transformVideo(
    input,
    lutAsset: 'assets/luts/sample.cube',
    lutIntensity: 0.75,
    cropSquareSize: 720,
  );
  await for (final event in events) {
    if (event.error != null) throw event.error!;
    final path = event.outputPath;
    if (path != null) return File(path);
  }
  throw StateError('No output file');
}
```

入力にはアプリが読み取れるローカルファイルを渡します。動画の選択や保存に必要な権限はアプリ側で管理します。出力は一時ファイルなので、残す場合はアプリの保存先へ移してください。サンプルの[保存処理](example/lib/editor.dart)は「写真に保存」を押したときだけ実行します。

| 引数 | 省略時 | 動作 |
|---|---|---|
| `lutAsset` | なし | `LUT_3D_SIZE` が 2〜128 の RGB データを使います。指定したファイルが見つからない場合はエラーになります。 |
| `lutIntensity` | `1.0` | `0.0` で元の色、`1.0` で全面適用します。 |
| `cropSquareSize` | 入力の短辺 | 出力の一辺を正の整数で指定します。LUT を省略しても正方形に切り抜きます。 |
| `flipHorizontally` | `false` | `true` で左右反転します。 |

## 進捗とエラー

Stream の購読で処理が始まります。変換中に別の変換を始めると、後のリクエストに `TRANSFORM_IN_PROGRESS` が返ります。最後の購読を解除すると、アプリはネイティブ側に変換の中止を要求します。

- `progress` が `1.0` でも書き出し中の場合があります。`outputPath` が届いたら完了、`error` が届いたら失敗です。範囲外の強度や空のパスは呼び出し時に `ArgumentError` になります。
- Android は Media3 から取得できた場合に中間の進捗を通知します。iOS は開始と完了を通知します。
- LUT の色補間、対応コーデック、出力可能なサイズは端末に依存します。対象端末で映像と音声を確認してください。

## テスト

```sh
flutter pub get
flutter analyze
flutter test
```

[Flutter のテスト](test/transform_video_test.dart) は開始直後の失敗、購読解除、競合、引数、完了通知を確認します。macOS で Xcode、Python 3.8 以上、FFmpeg が使える場合は、次のコマンドで [iOS の変換処理](ios/lut_transformer/Sources/lut_transformer/VideoTransformer.swift) を合成動画に適用し、画素と音声を検査できます。

```sh
python3 test/native/export_test.py
```

Android の [JVM テスト](android/src/test/kotlin/com/example/lut_transformer) は、サンプルアプリの `example/android` から `gradle :lut_transformer:testDebugUnitTest` で実行します。ローカルに Android SDK と対応する Gradle が必要です。

サンプルは Flutter 3.44 以上で動かします。端末での [結合テスト](example/integration_test/plugin_integration_test.dart) は以下の手順で実行します。320 × 320 の動画を続けて書き出し、各動画の寸法と長さ、中止後の再実行、存在しない LUT の指定を確認します。

```sh
cd example
flutter pub get
flutter test integration_test
```

[MIT License](LICENSE)
