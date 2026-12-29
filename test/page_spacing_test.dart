import 'package:extended_image/extended_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final double spacing in <double>[0, 8]) {
    testWidgets('keeps pages aligned with a gap of $spacing', (
      WidgetTester tester,
    ) async {
      final ExtendedPageController controller = ExtendedPageController(
        pageSpacing: spacing,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: ExtendedImageGesturePageView.builder(
            controller: controller,
            itemCount: 3,
            itemBuilder:
                (BuildContext context, int index) =>
                    ColoredBox(key: ValueKey<int>(index), color: Colors.blue),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final double width =
          tester.getSize(find.byType(ExtendedImageGesturePageView)).width;
      expect(tester.getSize(find.byKey(const ValueKey<int>(0))).width, width);
      controller.jumpToPage(1);
      await tester.pumpAndSettle();
      expect(controller.offset, width + spacing);
      expect(tester.getTopLeft(find.byKey(const ValueKey<int>(1))).dx, 0);
      controller.jumpToPage(2);
      await tester.pumpAndSettle();
      expect(controller.position.maxScrollExtent, 2 * (width + spacing));
      expect(tester.getTopLeft(find.byKey(const ValueKey<int>(2))).dx, 0);
    });

    for (final double fraction in <double>[0.75, 1]) {
      testWidgets(
        'preserves page 1 across a zero-width resize '
        '(fraction: $fraction, spacing: $spacing)',
        (WidgetTester tester) async {
          final ExtendedPageController controller = ExtendedPageController(
            viewportFraction: fraction,
            pageSpacing: spacing,
          );
          addTearDown(controller.dispose);
          final Widget gallery = GesturePageView.builder(
            controller: controller,
            itemCount: 3,
            itemBuilder:
                (BuildContext context, int index) =>
                    SizedBox.expand(key: ValueKey<int>(index)),
          );

          Future<void> resize(double width) async {
            await tester.pumpWidget(
              MaterialApp(
                home: Center(child: SizedBox(width: width, child: gallery)),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(tester.getSize(find.byWidget(gallery)).width, width);
          }

          await resize(800);
          controller.jumpToPage(1);
          await tester.pumpAndSettle();
          expect(controller.offset, 800 * fraction + spacing);
          await resize(600);
          expect(controller.offset, 600 * fraction + spacing);
          await resize(0);
          expect(controller.page, 1);
          await resize(800);
          expect(controller.page, 1);
          expect(controller.offset, 800 * fraction + spacing);
          expect(
            tester.getCenter(find.byKey(const ValueKey<int>(1))),
            tester.getCenter(find.byWidget(gallery)),
          );
        },
      );
    }
  }

  for (final Axis axis in Axis.values) {
    for (final bool reverse in <bool>[false, true]) {
      for (final bool padEnds in <bool>[false, true]) {
        testWidgets(
          'fractional pages settle with spacing ($axis, reverse: $reverse, '
          'padEnds: $padEnds)',
          (WidgetTester tester) => _checkFractionalPages(
            tester,
            axis: axis,
            reverse: reverse,
            padEnds: padEnds,
          ),
        );
      }
    }
  }
}

Future<void> _checkFractionalPages(
  WidgetTester tester, {
  required Axis axis,
  required bool reverse,
  required bool padEnds,
}) async {
  const double fraction = 0.75;
  const double spacing = 8;
  final ExtendedPageController controller = ExtendedPageController(
    viewportFraction: fraction,
    pageSpacing: spacing,
  );
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: GesturePageView.builder(
        controller: controller,
        scrollDirection: axis,
        reverse: reverse,
        padEnds: padEnds,
        itemCount: 3,
        itemBuilder:
            (BuildContext context, int index) =>
                ColoredBox(key: ValueKey<int>(index), color: Colors.blue),
      ),
    ),
  );

  final Finder view = find.byType(GesturePageView);
  final bool horizontal = axis == Axis.horizontal;
  final Size size = tester.getSize(view);
  final double extent = horizontal ? size.width : size.height;
  final double page = extent * fraction;
  final double inset = extent - page;
  final double stride = page + spacing;

  void expectPage(int index, double start) {
    final Rect rect = tester.getRect(find.byKey(ValueKey<int>(index)));
    expect(horizontal ? rect.width : rect.height, page);
    expect(horizontal ? rect.left : rect.top, reverse ? inset - start : start);
  }

  final double drag = extent * (reverse ? 0.6 : -0.6);
  await tester.drag(view, horizontal ? Offset(drag, 0) : Offset(0, drag));
  await tester.pumpAndSettle();
  expect(controller.offset, stride);
  expect(controller.page, 1);
  expectPage(1, padEnds ? inset / 2 : 0);

  controller.jumpToPage(2);
  await tester.pumpAndSettle();
  expect(
    controller.position.maxScrollExtent,
    2 * stride - (padEnds ? 0 : inset),
  );
  expect(controller.offset, controller.position.maxScrollExtent);
  expectPage(2, padEnds ? inset / 2 : inset);

  controller.jumpToPage(0);
  await tester.pumpAndSettle();
  expectPage(0, padEnds ? inset / 2 : 0);
}
