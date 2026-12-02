import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/services/entitlement_gate.dart';

void main() {
  test('recognizes the stable not-entitled error code', () {
    expect(
      EntitlementGate.isRequired(
        ApiException({
          'successful': false,
          'errorCode': 110,
          'message': 'An active entitlement is required for this action.',
        }),
      ),
      isTrue,
    );
    expect(EntitlementGate.webMessage,
        contains('purchased in the Happy Notes app'));
  });

  testWidgets('opens the native paywall for a gated action', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => EntitlementGate.present(
                context,
                ApiException({'errorCode': 110, 'message': 'gated'}),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Subscription'), findsOneWidget);
  });

  testWidgets('shows the in-app purchase message for a gated web action',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => EntitlementGate.present(
                context,
                ApiException({'errorCode': 110, 'message': 'gated'}),
                web: true,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pump();

    expect(find.text(EntitlementGate.webMessage), findsOneWidget);
  });
}
