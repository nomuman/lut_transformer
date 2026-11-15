# lut_transformer

Flutterから動画に3D LUT（`.cube`）の色変換を適用するプラグインです。AndroidはMedia3、iOSはAVFoundationとCore Imageで実装しています。

## 実装している機能

- `.cube`ファイルを使った動画の色変換
- LUTの強さを指定するAPI
- 中央を基準にした正方形への切り抜きとサイズ指定
- 左右反転
- 進捗、出力先、エラーを受け取るStream

両プラットフォームに変換処理があります。ただし、同じ引数で同じ画質・色・進捗になることまで確認したものではありません。

## 対応環境

| 項目 | リポジトリ内の設定 |
|---|---|
| Flutter | 3.32.0以上 |
| Dart | 3.8.0以上、4.0.0未満 |
| Android | minSdk 24、Media3 1.9.2 |
| iOS | podspecの対象はiOS 11以上 |
| Web・デスクトップ | プラグイン実装なし |

Flutterや利用するSDK自体の対応条件も満たす必要があります。上記は、このリポジトリの設定値であり実機検証済みの範囲ではありません。

## 導入

このリポジトリのコードを使う場合は、Flutterアプリの `pubspec.yaml` にGit依存を追加します。再現性が必要な場合は `ref` に確認したコミットSHAを指定してください。

```yaml
dependencies:
  lut_transformer:
    git:
      url: https://github.com/nomuman/lut_transformer.git
```

```sh
flutter pub get
```

`.cube`ファイルは利用するアプリ側のFlutter assetsに登録します。入力動画は端末上のファイルとして渡します。

## 使用例

```dart
import 'dart:io';
import 'package:lut_transformer/lut_transformer.dart';

Future<void> transform(File input) async {
  await for (final event in LutTransformer.transformVideo(
    input,
    lutAsset: 'assets/luts/sample.cube',
    lutIntensity: 1.0,
    flipHorizontally: false,
  )) {
    if (event.error != null) {
      throw event.error!;
    }
    if (event.outputPath != null) {
      print(event.outputPath);
    }
  }
}
```

Stream自体のエラーも呼び出し側で処理してください。画面への組み込み例は [example/lib/main.dart](example/lib/main.dart) にあります。

## プラットフォーム間の違いと制約

`cropSquareSize` を省略しても、両実装は動画の短辺を基準に正方形へ切り抜く処理を持ちます。「LUTを指定すれば切り抜かない」という動作ではありません。

Androidは変換中の進捗を取得します。iOSが通知する進捗は開始時の0と完了時の1です。

`lutIntensity` は0〜1を受け取りますが、中間値の処理は両実装で異なります。iOSの中間値では、LUT適用画像から元画像へ `CIDissolveTransition` で補間しています。Androidと同じ効き方を前提にせず、必要な値を実機で確認してください。

出力形式、動画の向き、音声、HDR、各コーデックの扱いは入力素材とプラットフォームに依存します。今回のREADME更新では実機変換や画質比較を行っていません。

## コードとテスト

| 場所 | 内容 |
|---|---|
| [lib](lib) | Flutter APIとMethodChannel・EventChannelの接続 |
| [android](android) | Media3による変換とCubeParser |
| [ios/Classes](ios/Classes) | AVFoundation・Core Imageによる変換 |
| [example](example) | サンプルアプリと結合テスト |
| [android/src/test](android/src/test) | パーサー・プラグインのテスト |

サンプルの結合テストは、対応する実行先を用意して `example` 内で `flutter test integration_test` を実行します。今回の文書更新ではビルド・テストを実行していません。

## ライセンス

[MIT](LICENSE)
