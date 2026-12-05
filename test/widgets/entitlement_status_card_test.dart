import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/entities/entitlement_status.dart';
import 'package:happy_notes/widgets/entitlement_status_card.dart';
import 'package:happy_notes/widgets/sparrow.dart';

EntitlementStatus _status(
  EntitlementPlan plan, {
  DateTime? trialEndsAt,
  DateTime? premiumExpiresAt,
  int daysLeft = 0,
  bool syncPaused = false,
}) {
  return EntitlementStatus(
    plan: plan,
    trialEndsAt: trialEndsAt,
    premiumExpiresAt: premiumExpiresAt,
    daysLeft: daysLeft,
    syncPaused: syncPaused,
  );
}

void main() {
  testWidgets('renders plan details and celebrates active paid plans',
      (tester) async {
    final futureExpiry = DateTime.now().add(const Duration(days: 30));
    final expiredExpiry = DateTime.now().subtract(const Duration(days: 1));

    await tester.pumpWidget(
      MaterialApp(
        home: ListView(
          children: [
            EntitlementStatusCard(
              status: _status(
                EntitlementPlan.trial,
                daysLeft: 7,
                trialEndsAt: DateTime.utc(2027, 1, 2),
              ),
            ),
            EntitlementStatusCard(status: _status(EntitlementPlan.free)),
            EntitlementStatusCard(
              status: _status(
                EntitlementPlan.premium,
                premiumExpiresAt: futureExpiry,
                syncPaused: true,
              ),
            ),
            EntitlementStatusCard(
              status: _status(
                EntitlementPlan.premium,
                premiumExpiresAt: expiredExpiry,
              ),
            ),
            EntitlementStatusCard(status: _status(EntitlementPlan.lifetime)),
          ],
        ),
      ),
    );

    expect(find.text('Plan: Trial'), findsOneWidget);
    expect(find.text('Plan: Free'), findsOneWidget);
    expect(find.text('Plan: Premium'), findsNWidgets(2));
    expect(find.text('Plan: Lifetime'), findsOneWidget);
    expect(find.text('7 days left in your free trial.'), findsOneWidget);
    expect(find.text('Sync is paused until a subscription is active.'),
        findsOneWidget);
    expect(find.byType(Sparrow), findsNWidgets(2));
  });

  testWidgets('keeps loading and failure states distinct from Free',
      (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: EntitlementStatusCard(
          status: null,
          isLoading: false,
          errorMessage: 'status unavailable',
          onRetry: () => retries++,
        ),
      ),
    );

    expect(find.text('Plan unavailable'), findsOneWidget);
    expect(find.text('status unavailable'), findsOneWidget);
    expect(find.text('Plan: Free'), findsNothing);
    await tester.tap(find.text('Retry'));
    expect(retries, 1);

    await tester.pumpWidget(
      const MaterialApp(
        home: EntitlementStatusCard(status: null, isLoading: true),
      ),
    );
    expect(find.text('Loading plan…'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('is tappable only when an action is supplied', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: EntitlementStatusCard(
          status: _status(EntitlementPlan.free),
          onTap: () => taps++,
        ),
      ),
    );

    expect(find.byType(InkWell), findsOneWidget);
    await tester.tap(find.text('Plan: Free'));
    expect(taps, 1);
  });
}
