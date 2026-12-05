import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:happy_notes/widgets/sparrow.dart';
import 'package:happy_notes/widgets/state_message.dart';

void main() {
  testWidgets('renders the empty message with a subtitle', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: HappyTheme.light(),
        home: const StateMessage(
          title: 'Nothing here',
          subtitle: 'Try again later',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Sparrow), findsOneWidget);
    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('Try again later'), findsOneWidget);
    expect(find.byType(ElevatedButton), findsNothing);
  });

  testWidgets('renders an error action with warning title color',
      (tester) async {
    var actionCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: HappyTheme.light(),
        home: StateMessage(
          variant: StateMessageVariant.error,
          title: 'Unable to load',
          actionLabel: 'Retry',
          onAction: () => actionCount++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final title = tester.widget<Text>(find.text('Unable to load'));
    expect(title.style?.color, HappyColors.light.warn);
    await tester.tap(find.text('Retry'));
    expect(actionCount, 1);
  });
}
