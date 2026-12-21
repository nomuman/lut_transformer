import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'editor.dart';

({int size, Uint8List bytes}) parsePreviewLut(String text) {
  final fields = text.trim().split(RegExp(r'\s+'));
  if (fields.length < 2 || fields.first != 'LUT_3D_SIZE') {
    throw const FormatException('Missing LUT size');
  }
  final size = int.parse(fields[1]);
  if (size < 2 || size > 128 || fields.length != 2 + 3 * size * size * size) {
    throw const FormatException('Invalid sample LUT size');
  }
  final bytes = Uint8List(4 * size * size * size);
  int cursor = 2;
  for (var i = 0; i < bytes.length; i += 4) {
    for (var channel = 0; channel < 3; channel++) {
      final value = double.parse(fields[cursor++]);
      if (!value.isFinite) throw const FormatException('Invalid channel');
      bytes[i + channel] = (value.clamp(0, 1) * 255).round();
    }
    bytes[i + 3] = 255;
  }
  return (size: size, bytes: bytes);
}

class PreviewLut {
  PreviewLut._(this._shader);
  final ui.FragmentShader _shader;
  final _tables = <Look, ui.Image>{};

  static Future<PreviewLut?> load() async {
    if (!ui.ImageFilter.isShaderFilterSupported) return null;
    PreviewLut? preview;
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/preview.frag',
      );
      preview = PreviewLut._(program.fragmentShader());
      for (final look in Look.values) {
        final asset = look.asset;
        if (asset == null) continue;
        final table = parsePreviewLut(await rootBundle.loadString(asset));
        final image = Completer<ui.Image>();
        ui.decodeImageFromPixels(
          table.bytes,
          table.size,
          table.size * table.size,
          ui.PixelFormat.rgba8888,
          image.complete,
        );
        preview._tables[look] = await image.future;
      }
      return preview;
    } catch (_) {
      preview?.dispose();
      return null;
    }
  }

  ui.ImageFilter filter(Look look, double strength) {
    final image = _tables[look]!;
    _shader
      ..setFloat(2, image.width.toDouble())
      ..setFloat(3, strength)
      ..setFloat(4, Platform.isIOS ? 1 : 0)
      ..setImageSampler(1, image, filterQuality: ui.FilterQuality.low);
    return ui.ImageFilter.shader(_shader);
  }

  void dispose() {
    _shader.dispose();
    for (final image in _tables.values) {
      image.dispose();
    }
  }
}
