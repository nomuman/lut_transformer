import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lut_transformer/lut_transformer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel('lut_transformer/method');
  const events = MethodChannel('lut_transformer/event');
  const codec = StandardMethodCodec();
  final calls = <String>[];
  final input = File('source.mov');
  late Future<void> Function(MethodCall) start;

  Future<void> send(Object value) => messenger.handlePlatformMessage(
    events.name,
    codec.encodeSuccessEnvelope(value),
    (_) {},
  );

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(events, (call) async {
      calls.add(call.method);
      return null;
    });
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call.method);
      await start(call);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockMethodCallHandler(events, null);
  });

  test(
    'listens before starting and reports an immediate start failure once',
    () async {
      start = (_) async => throw PlatformException(code: 'NO_ACTIVITY');
      final stream = LutTransformer.transformVideo(input);
      await Future<void>.delayed(Duration.zero);
      expect(calls, isEmpty);
      final event = await stream.single.timeout(const Duration(seconds: 3));
      expect((event.error as PlatformException).code, 'NO_ACTIVITY');
      expect(event.outputPath, isNull);
      expect(calls, ['listen', 'transformVideo', 'cancel']);
    },
  );

  test(
    'cancelling while listen is pending frees the channel for the next job',
    () async {
      final gate = Completer<void>();
      messenger.setMockMethodCallHandler(events, (call) async {
        calls.add(call.method);
        if (call.method == 'listen') await gate.future;
        return null;
      });
      start = (_) => send({'outputPath': 'second.mp4'});
      final subscription = LutTransformer.transformVideo(
        input,
      ).listen((_) => fail('job cancelled'));
      await subscription.cancel();
      gate.complete();
      final result = await LutTransformer.transformVideo(
        input,
      ).single.timeout(const Duration(seconds: 3));
      expect(result.outputPath, 'second.mp4');
      expect(calls, ['listen', 'cancel', 'listen', 'transformVideo', 'cancel']);
    },
  );

  test('passes the file and options and closes on the output path', () async {
    start = (call) async {
      expect(call.arguments, {
        'inputPath': 'source.mov',
        'lutAsset': 'sample.cube',
        'lutIntensity': 0.25,
        'flipHorizontally': true,
        'cropSquareSize': 640,
      });
      await send({'progress': 0.4});
      await send({'outputPath': 'out.mp4'});
    };
    final result = await LutTransformer.transformVideo(
      input,
      lutAsset: 'sample.cube',
      lutIntensity: 0.25,
      flipHorizontally: true,
      cropSquareSize: 640,
    ).toList().timeout(const Duration(seconds: 3));
    expect(result.map((e) => e.progress), [0.4, 1]);
    expect(result.last.outputPath, 'out.mp4');
    expect(result.last.error, isNull);
  });

  test('the native end marker belongs to the completed job', () async {
    final channel = ServicesBinding.instance.channelBuffers;
    start = (_) async {
      channel.push(
        events.name,
        codec.encodeSuccessEnvelope({'outputPath': 'first.mp4'}),
        (_) {},
      );
      channel.push(events.name, null, (_) {});
    };
    final first = await LutTransformer.transformVideo(
      input,
    ).single.timeout(const Duration(seconds: 3));
    expect(first.outputPath, 'first.mp4');
    start = (_) => send({'outputPath': 'second.mp4'});
    final second = await LutTransformer.transformVideo(
      input,
    ).single.timeout(const Duration(seconds: 3));
    expect(second.error, isNull);
    expect(second.outputPath, 'second.mp4');
  });

  test('a restart waits for cancellation and ignores late progress', () async {
    final started = Completer<void>();
    final stopped = Completer<void>();
    messenger.setMockMethodCallHandler(events, (call) async {
      calls.add(call.method);
      if (call.method == 'cancel') await stopped.future;
      return null;
    });
    start = (_) async => started.complete();
    final first = LutTransformer.transformVideo(
      input,
    ).listen((_) => fail('cancelled'));
    await started.future;
    await first.cancel();
    start = (_) => send({'outputPath': 'next.mp4'});
    final next = LutTransformer.transformVideo(input).toList();
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['listen', 'transformVideo', 'cancel']);
    await send({'progress': 0.75});
    await messenger.handlePlatformMessage(events.name, null, (_) {});
    stopped.complete();
    final result = await next.timeout(const Duration(seconds: 3));
    expect(result.single.outputPath, 'next.mp4');
    expect(calls, [
      'listen',
      'transformVideo',
      'cancel',
      'listen',
      'transformVideo',
      'cancel',
    ]);
  });

  test('a second request cannot steal events from a running job', () async {
    final ready = Completer<void>();
    start = (_) async => ready.complete();
    final first = LutTransformer.transformVideo(input).single;
    await ready.future;
    final error = (await LutTransformer.transformVideo(input).single).error;
    expect((error as PlatformException).code, 'TRANSFORM_IN_PROGRESS');
    await send({'outputPath': 'first.mp4'});
    expect((await first).outputPath, 'first.mp4');
    expect(calls, ['listen', 'transformVideo', 'cancel']);
  });

  test('preserves native error codes on both platforms', () async {
    start = (_) =>
        send({'errorCode': 'LUT_PARSE_ERROR', 'errorMessage': 'bad data'});
    final ios =
        (await LutTransformer.transformVideo(input).single).error
            as PlatformException;
    expect(ios.code, 'LUT_PARSE_ERROR');
    expect(ios.message, 'bad data');
    start = (_) => messenger.handlePlatformMessage(
      events.name,
      codec.encodeErrorEnvelope(code: 'SETUP_FAILED'),
      (_) {},
    );
    final android =
        (await LutTransformer.transformVideo(input).single).error
            as PlatformException;
    expect(android.code, 'SETUP_FAILED');
  });

  test('100% progress can still be followed by an export failure', () async {
    start = (_) async {
      await send({'progress': 1.0});
      await send({'errorCode': 'EXPORT_FAILED'});
    };
    final events = await LutTransformer.transformVideo(input).toList();
    expect(events, hasLength(2));
    expect(events.first.progress, 1);
    expect(events.first.outputPath, isNull);
    expect(events.first.error, isNull);
    expect((events.last.error as PlatformException).code, 'EXPORT_FAILED');
    expect(calls, ['listen', 'transformVideo', 'cancel']);
  });

  test('a blank output path fails once and frees the next export', () async {
    for (final path in ['', '   ']) {
      start = (_) => send({'progress': 1.0, 'outputPath': path});
      final event = await LutTransformer.transformVideo(
        input,
      ).single.timeout(const Duration(seconds: 3));
      expect(event.outputPath, isNull);
      expect((event.error as PlatformException).code, 'INCOMPLETE_TRANSFORM');
    }
    start = (_) => send({'outputPath': 'my video.mp4'});
    final next = await LutTransformer.transformVideo(input).single;
    expect(next.outputPath, 'my video.mp4');
    expect(calls.where((call) => call == 'cancel'), hasLength(3));
  });

  test('reports malformed progress and unexpected end of stream', () async {
    start = (_) => send({'progress': double.nan});
    final bad =
        (await LutTransformer.transformVideo(input).single).error
            as PlatformException;
    expect(bad.code, 'INVALID_PROGRESS');
    start = (_) => messenger.handlePlatformMessage(events.name, null, (_) {});
    final incomplete =
        (await LutTransformer.transformVideo(input).single).error
            as PlatformException;
    expect(incomplete.code, 'INCOMPLETE_TRANSFORM');
  });

  test('rejects invalid parameters before starting native work', () {
    for (final value in [double.nan, double.infinity, -0.1, 1.1]) {
      expect(
        () => LutTransformer.transformVideo(input, lutIntensity: value),
        throwsArgumentError,
      );
    }
    for (final size in [-1, 0, 1 << 32]) {
      expect(
        () => LutTransformer.transformVideo(input, cropSquareSize: size),
        throwsArgumentError,
      );
    }
    expect(
      () => LutTransformer.transformVideo(input, lutAsset: '  '),
      throwsArgumentError,
    );
    expect(() => LutTransformer.transformVideo(File('')), throwsArgumentError);
    expect(calls, isEmpty);
  });
}
