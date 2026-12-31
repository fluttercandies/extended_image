import 'package:extended_image/src/editor/editor_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('editor mask follows material_ui theme colors', (
    WidgetTester tester,
  ) async {
    const Color background = Color(0xFFC81133);
    Color? idleMask;
    Color? activeMask;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(scaffoldBackgroundColor: background),
        home: Builder(
          builder: (BuildContext context) {
            idleMask = defaultEditorMaskColorHandler(context, false);
            activeMask = defaultEditorMaskColorHandler(context, true);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(idleMask, background.withValues(alpha: 0.8));
    expect(activeMask, background.withValues(alpha: 0.4));
  });
}
