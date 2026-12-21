import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lut_transformer_example/editor.dart';
import 'package:lut_transformer_example/preview_lut.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('load both sample LUTs in red, green, blue order', () async {
    final mono = parsePreviewLut(await rootBundle.loadString(Look.mono.asset!));
    expect(mono.size, 2);
    expect(mono.bytes, [
      for (final v in [0, 54, 182, 237, 18, 73, 201, 255]) ...[v, v, v, 255],
    ]);
    final coast = parsePreviewLut(
      await rootBundle.loadString(Look.coast.asset!),
    );
    expect(coast.size, 16);
    expect(coast.bytes.length, 16 * 16 * 16 * 4);
    expect(coast.bytes.take(4), [2, 10, 10, 255]);
    expect(coast.bytes.sublist(coast.bytes.length - 4), [252, 249, 246, 255]);
  });

  test('reject incomplete or malformed sample tables', () {
    for (final data in [
      'LUT_3D_SIZE 16\n0 0 0',
      'LUT_3D_SIZE 0',
      'LUT_3D_SIZE 2\n${"0 0 0\n" * 7}NaN 0 0',
      '0 0 0',
    ]) {
      expect(() => parsePreviewLut(data), throwsFormatException);
    }
  });
}
