import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/apis/entitlement_api.dart';
import 'package:happy_notes/entities/entitlement_status.dart';
import 'package:happy_notes/providers/entitlement_provider.dart';
import 'package:happy_notes/screens/main_menu.dart';
import 'package:happy_notes/screens/navigation/bottom_navigation.dart';
import 'package:happy_notes/screens/navigation/rail_navigation.dart';
import 'package:happy_notes/services/entitlement_service.dart';
import 'package:happy_notes/services/subscription_service.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../test_helpers/widget_test_harness.dart';

class _FakeEntitlementService extends EntitlementService {
  final EntitlementStatus result;

  _FakeEntitlementService(this.result)
      : super(entitlementApi: EntitlementApi(dio: Dio()));

  @override
  Future<EntitlementStatus> getStatus() async => result;
}

class _NoopInAppPurchase implements InAppPurchase {
  @override
  noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

EntitlementProvider _trialProvider(DateTime trialEndsAt) {
  return EntitlementProvider(
    entitlementService: _FakeEntitlementService(
      EntitlementStatus(
        plan: EntitlementPlan.trial,
        trialEndsAt: trialEndsAt,
        premiumExpiresAt: null,
        daysLeft: 7,
        syncPaused: false,
      ),
    ),
    subscriptionService: SubscriptionService(
      store: _NoopInAppPurchase(),
      platform: TargetPlatform.android,
      isWeb: true,
      productId: 'test.product',
    ),
    isWeb: true,
    platform: TargetPlatform.android,
  );
}

void main() {
  setUpAll(() async {
    // Ensure dotenv is loaded before any widget tests
    await dotenv.load(fileName: '.env');
    // Register mocks for all network APIs
    registerTestMocks();
  });

  setUp(() {
    registerTestMocks();
  });

  tearDown(() async {
    await GetIt.instance.reset();
  });

  testWidgets('MainMenu renders without error', (WidgetTester tester) async {
    await tester.pumpWidget(
      buildWidgetTestHarness(const MainMenu()),
    );

    // Wait for initial async operations to complete
    await tester.pumpAndSettle();

    expect(find.byType(MainMenu), findsOneWidget);
  });

  testWidgets('shows the seven-day reminder once across rebuilds and mounts',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final trialEndsAt = DateTime.utc(2027, 1, 2);
    final firstProvider = _trialProvider(trialEndsAt);
    await firstProvider.refreshStatus();

    EntitlementProvider currentProvider = firstProvider;
    void Function(EntitlementProvider)? replaceProvider;
    await tester.pumpWidget(
      buildWidgetTestHarness(
        StatefulBuilder(
          builder: (context, setState) {
            replaceProvider = (provider) {
              setState(() => currentProvider = provider);
            };
            return ChangeNotifierProvider<EntitlementProvider>.value(
              value: currentProvider,
              child: MainMenu(key: ValueKey(currentProvider)),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your trial is nearly over'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    firstProvider.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Your trial is nearly over'), findsNothing);

    final secondProvider = _trialProvider(trialEndsAt);
    await secondProvider.refreshStatus();
    replaceProvider!(secondProvider);
    await tester.pumpAndSettle();
    expect(find.text('Your trial is nearly over'), findsNothing);

    firstProvider.dispose();
    secondProvider.dispose();
  });

  testWidgets('uses bottom navigation below the breakpoint and rail at 600',
      (tester) async {
    var width = 390.0;
    void Function(double)? setWidth;
    await tester.pumpWidget(
      buildWidgetTestHarness(
        StatefulBuilder(
          builder: (context, setState) {
            setWidth = (nextWidth) => setState(() => width = nextWidth);
            return MediaQuery(
              data: MediaQueryData(size: Size(width, 800)),
              child: const MainMenu(),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(BottomNavigation), findsOneWidget);
    expect(find.byType(RailNavigation), findsNothing);
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Memories'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);
    expect(find.text('Tags'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.byKey(const ValueKey('e2e-nav-search')), findsOneWidget);

    setWidth!(800);
    await tester.pumpAndSettle();
    expect(find.byType(RailNavigation), findsOneWidget);
    expect(find.byType(BottomNavigation), findsNothing);
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).labelType,
      NavigationRailLabelType.all,
    );
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.byKey(const ValueKey('e2e-nav-search')), findsOneWidget);
  });

  testWidgets('navigation destinations report their stable indices',
      (tester) async {
    final bottomIndices = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: BottomNavigation(
          currentIndex: indexNotes,
          onTap: bottomIndices.add,
        ),
      ),
    );
    await tester.tap(find.text('Search'));
    await tester.pump();
    await tester.tap(find.text('Settings'));
    await tester.pump();
    expect(bottomIndices, [indexSearch, indexSettings]);

    final railIndices = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: RailNavigation(
          selectedIndex: indexNotes,
          onDestinationSelected: railIndices.add,
        ),
      ),
    );
    await tester.tap(find.text('Tags'));
    await tester.pump();
    expect(railIndices, [indexTags]);
  });

  testWidgets('system back opens the quit confirmation', (tester) async {
    final platformCalls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        platformCalls.add(call);
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(
      buildWidgetTestHarness(
        const MediaQuery(
          data: MediaQueryData(size: Size(390, 800)),
          child: MainMenu(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Yes to quit Happy Notes'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Yes to quit Happy Notes'), findsNothing);
    expect(
      platformCalls.where((call) => call.method == 'SystemNavigator.pop'),
      isEmpty,
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(
      platformCalls.where((call) => call.method == 'SystemNavigator.pop'),
      hasLength(1),
    );
  });
}
