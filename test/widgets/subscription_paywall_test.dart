import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/screens/subscription/subscription_paywall.dart';

void main() {
  testWidgets('web paywall shows only the in-app purchase message',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SubscriptionPaywall(isWeb: true)),
    );

    expect(
      find.text('Subscriptions are purchased in the Happy Notes app.'),
      findsOneWidget,
    );
    expect(find.text('Restore purchases'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('mobile paywall reports unavailable stores without a provider',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SubscriptionPaywall(isWeb: false)),
    );

    expect(find.text('Subscriptions are not available right now.'),
        findsOneWidget);
    expect(
      find.text('Subscriptions are purchased in the Happy Notes app.'),
      findsNothing,
    );
  });
}
