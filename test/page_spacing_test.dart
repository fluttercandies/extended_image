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
  }
}
