import 'dart:ui' as ui;

import 'package:extended_image/extended_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// An image stream whose frames are pushed by the test.
class _FrameCompleter extends ImageStreamCompleter {
  /// Hands [frame] over to the stream, like a decoded frame of a GIF.
  void emit(ui.Image frame) => setImage(ImageInfo(image: frame));

  bool get isListenedTo => hasListeners;
}

class _FrameProvider extends ImageProvider<_FrameProvider> {
  final _FrameCompleter completer = _FrameCompleter();
  int loadCount = 0;

  @override
  Future<_FrameProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_FrameProvider>(this);

  @override
  ImageStreamCompleter loadImage(
    _FrameProvider key,
    ImageDecoderCallback decode,
  ) {
    loadCount++;
    return completer;
  }
}

/// An endless animation that counts how many frames have been decoded.
class _CountingCodec implements ui.Codec {
  _CountingCodec(this.frames);

  final List<ui.Image> frames;
  int decoded = 0;

  @override
  int get frameCount => frames.length;

  @override
  int get repetitionCount => -1;

  @override
  Future<ui.FrameInfo> getNextFrame() async =>
      _Frame(frames[decoded++ % frames.length].clone());

  @override
  void dispose() {}
}

class _Frame implements ui.FrameInfo {
  _Frame(this.image);

  @override
  final ui.Image image;

  @override
  Duration get duration => const Duration(milliseconds: 100);
}

/// Plays a [_CountingCodec] with Flutter's own animated image stream.
class _CodecProvider extends ImageProvider<_CodecProvider> {
  _CodecProvider(this.codec);

  final _CountingCodec codec;

  @override
  Future<_CodecProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_CodecProvider>(this);

  @override
  ImageStreamCompleter loadImage(
    _CodecProvider key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(
    codec: SynchronousFuture<ui.Codec>(codec),
    scale: 1,
  );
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

  testWidgets('animate: false stops decoding, animate: true resumes it', (
    WidgetTester tester,
  ) async {
    final _CountingCodec codec = _CountingCodec(await createFrames(tester, 3));
    final _CodecProvider provider = _CodecProvider(codec);

    Future<int> decodedDuringOneSecond() async {
      final int before = codec.decoded;
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      return codec.decoded - before;
    }

    await tester.pumpWidget(build(provider, animate: false));
    await tester.pump();
    // The stream may have started on the next frame before it was stopped.
    await tester.pump(const Duration(milliseconds: 100));
    expect(shown(tester), isFrame(codec.frames[0]));
    expect(await decodedDuringOneSecond(), 0);
    expect(shown(tester), isFrame(codec.frames[0]));

    await tester.pumpWidget(build(provider, animate: true));
    expect(shown(tester), isFrame(codec.frames[0]));
    expect(await decodedDuringOneSecond(), greaterThan(5));

    await tester.pumpWidget(build(provider, animate: false));
    final ui.Image frozen = shown(tester)!;
    await tester.pump(const Duration(milliseconds: 100));
    expect(await decodedDuringOneSecond(), 0);
    expect(shown(tester), same(frozen));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('animate: false does not listen again when tickers resume', (
    WidgetTester tester,
  ) async {
    final List<ui.Image> frames = await createFrames(tester, 2);
    final _FrameProvider provider = _FrameProvider();
    await tester.pumpWidget(build(provider, animate: false));
    expect(provider.completer.isListenedTo, isTrue);
    await emit(tester, provider, frames[0]);
    expect(provider.completer.isListenedTo, isFalse);

    await tester.pumpWidget(
      build(provider, animate: false, tickerEnabled: false),
    );
    await tester.pumpWidget(build(provider, animate: false));

    expect(provider.completer.isListenedTo, isFalse);
    expect(shown(tester), isFrame(frames[0]));
  });

  testWidgets('animate: false set while tickers are off still loads a frame', (
    WidgetTester tester,
  ) async {
    final List<ui.Image> frames = await createFrames(tester, 1);
    final _FrameProvider provider = _FrameProvider();
    await tester.pumpWidget(
      build(provider, animate: false, tickerEnabled: false),
    );
    await emit(tester, provider, frames[0]);
    expect(shown(tester), isNull);

    await tester.pumpWidget(build(provider, animate: false));
    expect(shown(tester), isFrame(frames[0]));
    expect(provider.completer.isListenedTo, isFalse);
  });

  testWidgets('a frozen image does not stop another one that is playing', (
    WidgetTester tester,
  ) async {
    final List<ui.Image> frames = await createFrames(tester, 3);
    final _FrameProvider provider = _FrameProvider();
    await tester.pumpWidget(
      Column(
        children: <Widget>[
          build(provider, animate: false),
          build(provider, animate: true),
        ],
      ),
    );
    ui.Image? shownAt(int index) =>
        tester
            .widget<ExtendedRawImage>(find.byType(ExtendedRawImage).at(index))
            .image;

    for (final ui.Image frame in frames) {
      await emit(tester, provider, frame);
      expect(shownAt(0), isFrame(frames[0]));
      expect(shownAt(1), isFrame(frame));
    }
  });

  testWidgets('a frozen image can be reloaded', (WidgetTester tester) async {
    final _CountingCodec codec = _CountingCodec(await createFrames(tester, 3));
    await tester.pumpWidget(build(_CodecProvider(codec), animate: false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final ui.Image before = shown(tester)!;

    final ExtendedImageState state =
        tester.state(find.byType(ExtendedImage)) as ExtendedImageState;
    state.reLoadImage();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(shown(tester), isNotNull);
    expect(shown(tester), isNot(same(before)));
    expect(shown(tester)!.debugDisposed, isFalse);
    expect(before.debugDisposed, isTrue);
  });

  testWidgets('a frozen image evicted from the cache is not reloaded', (
    WidgetTester tester,
  ) async {
    final List<ui.Image> frames = await createFrames(tester, 2);
    final _FrameProvider provider = _FrameProvider();
    Widget withInsets(double bottom, {required bool animate}) => MediaQuery(
      data: MediaQueryData(viewInsets: EdgeInsets.only(bottom: bottom)),
      child: build(provider, animate: animate),
    );
    await tester.pumpWidget(withInsets(0, animate: false));
    await emit(tester, provider, frames[0]);
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();

    // For example the keyboard opening.
    await tester.pumpWidget(withInsets(100, animate: false));
    expect(shown(tester), isFrame(frames[0]));
    expect(provider.loadCount, 1);

    // The stream is still usable.
    await tester.pumpWidget(withInsets(100, animate: true));
    await emit(tester, provider, frames[1]);
    expect(shown(tester), isFrame(frames[1]));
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

    // Resumes from the stream's current frame.
    await tester.pumpWidget(build(provider, animate: true));
    expect(shown(tester), isFrame(frames[3]));
    await emit(tester, provider, frames[4]);
    expect(shown(tester), isFrame(frames[4]));
    expect(openHandles(frames[1]), 1);
    expect(openHandles(frames[3]), 1);
  });
}
