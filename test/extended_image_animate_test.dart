import 'dart:ui' as ui;

import 'package:extended_image/extended_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// An image stream whose frames are pushed by the test.
class _FrameCompleter extends ImageStreamCompleter {
  /// Hands [frame] over to the stream, like a decoded frame of a GIF.
  void emit(ui.Image frame) => setImage(ImageInfo(image: frame));
}

class _FrameProvider extends ImageProvider<_FrameProvider> {
  final _FrameCompleter completer = _FrameCompleter();

  @override
  Future<_FrameProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_FrameProvider>(this);

  @override
  ImageStreamCompleter loadImage(
    _FrameProvider key,
    ImageDecoderCallback decode,
  ) => completer;
}

void main() {
  Future<List<ui.Image>> createFrames(WidgetTester tester, int count) async {
    final List<ui.Image> frames = <ui.Image>[];
    await tester.runAsync(() async {
      for (int i = 0; i < count; i++) {
        frames.add(await createTestImage(width: 10, height: 10, cache: false));
      }
    });
    return frames;
  }

  Widget build(
    ImageProvider provider, {
    bool? animate,
    bool gaplessPlayback = false,
    bool tickerEnabled = true,
  }) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: TickerMode(
        enabled: tickerEnabled,
        child:
            animate == null
                ? ExtendedImage(
                  image: provider,
                  enableLoadState: false,
                  gaplessPlayback: gaplessPlayback,
                )
                : ExtendedImage(
                  image: provider,
                  enableLoadState: false,
                  gaplessPlayback: gaplessPlayback,
                  animate: animate,
                ),
      ),
    );
  }

  ui.Image? shown(WidgetTester tester) =>
      tester.widget<ExtendedRawImage>(find.byType(ExtendedRawImage)).image;

  Matcher isFrame(ui.Image frame) => predicate<ui.Image?>(
    (ui.Image? image) =>
        image != null && !image.debugDisposed && image.isCloneOf(frame),
    'is a live clone of the expected frame',
  );

  // Handles to the frame's pixels that nobody has disposed yet.
  int openHandles(ui.Image frame) =>
      frame.debugGetOpenHandleStackTraces()!.length;

  // Counting handles needs one that stays open, so the stream gets a clone and
  // the test keeps the original: a frame nobody else holds has exactly 1.
  Future<void> emit(
    WidgetTester tester,
    _FrameProvider provider,
    ui.Image frame,
  ) async {
    provider.completer.emit(frame.clone());
    await tester.pump();
    // Replaced frames are disposed in a post-frame callback.
    await tester.pump();
  }

  setUp(() {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  });

  testWidgets('plays every frame and disposes replaced ones by default', (
    WidgetTester tester,
  ) async {
    final List<ui.Image> frames = await createFrames(tester, 3);
    final _FrameProvider provider = _FrameProvider();
    await tester.pumpWidget(build(provider));

    for (final ui.Image frame in frames) {
      await emit(tester, provider, frame);
      expect(shown(tester), isFrame(frame));
    }
    expect(openHandles(frames[0]), 1);
    expect(openHandles(frames[1]), 1);
  });

  testWidgets('animate: false keeps the first frame and disposes the rest', (
    WidgetTester tester,
  ) async {
    final List<ui.Image> frames = await createFrames(tester, 4);
    final _FrameProvider provider = _FrameProvider();
    await tester.pumpWidget(build(provider, animate: false));

    for (final ui.Image frame in frames) {
      await emit(tester, provider, frame);
      expect(shown(tester), isFrame(frames[0]));
    }
    expect(openHandles(frames[1]), 1);
    expect(openHandles(frames[2]), 1);

    // Unmounting releases the frame that was on screen.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(openHandles(frames[0]), 1);
  });

  testWidgets('animate: false disposes the frame received on re-listening', (
    WidgetTester tester,
  ) async {
    final List<ui.Image> frames = await createFrames(tester, 2);
    final _FrameProvider provider = _FrameProvider();
    await tester.pumpWidget(build(provider, animate: false));
    await emit(tester, provider, frames[0]);
    await emit(tester, provider, frames[1]);
    final int before = openHandles(frames[1]);

    // Listening again synchronously delivers the stream's current frame.
    await tester.pumpWidget(
      build(provider, animate: false, tickerEnabled: false),
    );
    await tester.pumpWidget(build(provider, animate: false));
    await tester.pump();

    expect(shown(tester), isFrame(frames[0]));
    expect(openHandles(frames[1]), before);
  });

  testWidgets('animate: false shows the current frame of a playing stream', (
    WidgetTester tester,
  ) async {
    final List<ui.Image> frames = await createFrames(tester, 3);
    final _FrameProvider provider = _FrameProvider();
    // Another listener is already playing this image.
    final ImageStreamListener other = ImageStreamListener(
      (ImageInfo info, bool _) => info.dispose(),
    );
    provider.completer.addListener(other);
    addTearDown(() => provider.completer.removeListener(other));
    await emit(tester, provider, frames[0]);
    await emit(tester, provider, frames[1]);

    await tester.pumpWidget(build(provider, animate: false));
    expect(shown(tester), isFrame(frames[1]));

    await emit(tester, provider, frames[2]);
    expect(shown(tester), isFrame(frames[1]));
  });

  for (final bool gaplessPlayback in <bool>[false, true]) {
    testWidgets('animate: false shows the first frame of a new image '
        '(gaplessPlayback: $gaplessPlayback)', (WidgetTester tester) async {
      final List<ui.Image> frames = await createFrames(tester, 4);
      final _FrameProvider first = _FrameProvider();
      final _FrameProvider second = _FrameProvider();
      await tester.pumpWidget(
        build(first, animate: false, gaplessPlayback: gaplessPlayback),
      );
      await emit(tester, first, frames[0]);
      await emit(tester, first, frames[1]);

      await tester.pumpWidget(
        build(second, animate: false, gaplessPlayback: gaplessPlayback),
      );
      expect(shown(tester), gaplessPlayback ? isFrame(frames[0]) : isNull);

      await emit(tester, second, frames[2]);
      await emit(tester, second, frames[3]);
      expect(shown(tester), isFrame(frames[2]));
      expect(openHandles(frames[0]), 1);
    });
  }

  testWidgets('toggling animate freezes and resumes the same image', (
    WidgetTester tester,
  ) async {
    final List<ui.Image> frames = await createFrames(tester, 5);
    final _FrameProvider provider = _FrameProvider();
    await tester.pumpWidget(build(provider, animate: true));
    await emit(tester, provider, frames[0]);
    await emit(tester, provider, frames[1]);

    // Freezes on the current frame, not on the first one.
    await tester.pumpWidget(build(provider, animate: false));
    await emit(tester, provider, frames[2]);
    await emit(tester, provider, frames[3]);
    expect(shown(tester), isFrame(frames[1]));
    expect(openHandles(frames[2]), 1);

    // Resumes with the next frame the stream delivers.
    await tester.pumpWidget(build(provider, animate: true));
    expect(shown(tester), isFrame(frames[1]));
    await emit(tester, provider, frames[4]);
    expect(shown(tester), isFrame(frames[4]));
    expect(openHandles(frames[1]), 1);
    expect(openHandles(frames[3]), 1);
  });
}
