import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:dio/dio.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/apis/entitlement_api.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/entities/entitlement_status.dart';
import 'package:happy_notes/entities/user_settings.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/providers/entitlement_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/settings/settings.dart';
import 'package:happy_notes/services/entitlement_service.dart';
import 'package:happy_notes/services/subscription_service.dart';
import 'package:happy_notes/widgets/entitlement_status_card.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../test_helpers/seq_logger_setup.dart';

class StubAuthProvider extends ChangeNotifier implements AuthProvider {
  int logoutCalls = 0;

  @override
  String? get token => null;

  @override
  bool get isAuthenticated => false;

  @override
  bool get isLoading => false;

  @override
  String? get error => null;

  @override
  bool get isInitialized => true;

  @override
  int? get currentUserId => null;

  @override
  String? get currentUserEmail => null;

  @override
  Future<void> initAuth() async {}

  @override
  Future<bool> login(String username, String password) async => false;

  @override
  Future<bool> register(String username, String email, String password) async =>
      false;

  @override
  Future<bool> signInWithGoogle(String idToken) async => false;

  @override
  Future<bool> deleteAccount({String? password, String? idToken}) async =>
      false;

  @override
  Future<void> logout() async {
    logoutCalls++;
  }

  @override
  Future<void> retryAuth() async {}
}

class _FakeEntitlementService extends EntitlementService {
  EntitlementStatus? result;
  Object? failure;

  _FakeEntitlementService({this.result})
      : super(entitlementApi: EntitlementApi(dio: Dio()));

  @override
  Future<EntitlementStatus> getStatus() async {
    final failure = this.failure;
    if (failure != null) throw failure;
    return result!;
  }
}

class _NoopInAppPurchase implements InAppPurchase {
  @override
  noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

EntitlementProvider _provider(_FakeEntitlementService service) {
  return EntitlementProvider(
    entitlementService: service,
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

EntitlementStatus _status(
  EntitlementPlan plan, {
  int daysLeft = 0,
  DateTime? trialEndsAt,
  DateTime? premiumExpiresAt,
}) {
  return EntitlementStatus(
    plan: plan,
    trialEndsAt: trialEndsAt,
    premiumExpiresAt: premiumExpiresAt,
    daysLeft: daysLeft,
    syncPaused: false,
  );
}

Future<void> _pumpSettings(
    WidgetTester tester, EntitlementProvider provider) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: StubAuthProvider()),
        ChangeNotifierProvider<EntitlementProvider>.value(value: provider),
      ],
      child: const MaterialApp(home: Settings()),
    ),
  );
  await tester.pump();
  await tester.scrollUntilVisible(
    find.byType(EntitlementStatusCard),
    500,
  );
}

void main() {
  group('Settings widget', () {
    setUp(() async {
      setupSeqLoggerForTesting();
      await GetIt.instance.reset();
      di.init();
      PackageInfo.setMockInitialValues(
        appName: 'HappyNotes',
        packageName: 'com.shukebeta.happynotes',
        version: '2.0.0',
        buildNumber: '101',
        buildSignature: '',
      );
      UserSession().userSettings = [
        UserSettings(
            id: 1,
            userId: 123,
            settingName: AppConstants.markdownIsEnabled,
            settingValue: '0'),
        UserSettings(
            id: 2,
            userId: 123,
            settingName: AppConstants.privateNoteOnlyIsEnabled,
            settingValue: '0'),
        UserSettings(
            id: 3,
            userId: 123,
            settingName: AppConstants.pageSize,
            settingValue: '20'),
        UserSettings(
            id: 4,
            userId: 123,
            settingName: AppConstants.timezone,
            settingValue: 'Pacific/Auckland'),
      ];
    });

    tearDown(() async {
      UserSession().userSettings = null;
      await GetIt.instance.reset();
    });

    testWidgets('rebuild reflects latest settings from user session',
        (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: StubAuthProvider(),
          child: const MaterialApp(home: Settings()),
        ),
      );
      await tester.pump();

      var switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
      expect(switches[0].value, isFalse);
      expect(switches[1].value, isFalse);

      UserSession().userSettings = [
        UserSettings(
            id: 1,
            userId: 123,
            settingName: AppConstants.markdownIsEnabled,
            settingValue: '1'),
        UserSettings(
            id: 2,
            userId: 123,
            settingName: AppConstants.privateNoteOnlyIsEnabled,
            settingValue: '1'),
        UserSettings(
            id: 3,
            userId: 123,
            settingName: AppConstants.pageSize,
            settingValue: '20'),
        UserSettings(
            id: 4,
            userId: 123,
            settingName: AppConstants.timezone,
            settingValue: 'Pacific/Auckland'),
      ];

      final dynamic state = tester.state<SettingsState>(find.byType(Settings));
      state.setState(() {});
      await tester.pump();

      switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
      expect(switches[0].value, isTrue);
      expect(switches[1].value, isTrue);
    });

    testWidgets('shows sync-target entries including Fanfou and Ember',
        (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: StubAuthProvider(),
          child: const MaterialApp(home: Settings()),
        ),
      );
      await tester.pump();

      for (final label in [
        'Telegram Sync',
        'Mastodon Sync',
        'Fanfou Sync',
        'Ember Sync',
      ]) {
        if (find.text(label).evaluate().isEmpty) {
          await tester.drag(find.byType(ListView), const Offset(0, -500));
          await tester.pumpAndSettle();
        }
        expect(find.text(label), findsOneWidget);
      }
    });

    testWidgets('renders every plan and detail on the Settings surface',
        (tester) async {
      final service = _FakeEntitlementService(
        result: _status(
          EntitlementPlan.trial,
          daysLeft: 7,
          trialEndsAt: DateTime.utc(2027, 1, 2),
        ),
      );
      final provider = _provider(service);
      await provider.refreshStatus();
      await _pumpSettings(tester, provider);

      expect(find.text('Plan: Trial'), findsOneWidget);
      expect(find.text('7 days left in your free trial.'), findsOneWidget);

      service.result = _status(EntitlementPlan.free);
      await provider.refreshStatus();
      await tester.pump();
      expect(find.text('Plan: Free'), findsOneWidget);

      service.result = _status(
        EntitlementPlan.premium,
        premiumExpiresAt: DateTime.utc(2027, 1, 2),
      );
      await provider.refreshStatus();
      await tester.pump();
      expect(find.text('Plan: Premium'), findsOneWidget);
      expect(find.textContaining('Premium until'), findsOneWidget);

      service.result = _status(EntitlementPlan.lifetime);
      await provider.refreshStatus();
      await tester.pump();
      expect(find.text('Plan: Lifetime'), findsOneWidget);
      expect(find.text('Lifetime access.'), findsOneWidget);
      provider.dispose();
    });

    testWidgets('does not present an unloaded or failed status as Free',
        (tester) async {
      final service = _FakeEntitlementService();
      final provider = _provider(service);
      service.failure = StateError('status unavailable');
      await provider.refreshStatus();
      await _pumpSettings(tester, provider);

      expect(find.text('Plan unavailable'), findsOneWidget);
      expect(find.textContaining('status unavailable'), findsOneWidget);
      expect(find.text('Plan: Free'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);

      service.failure = null;
      service.result = _status(EntitlementPlan.premium);
      await provider.refreshStatus();
      await tester.pump();
      expect(find.text('Plan: Premium'), findsOneWidget);

      service.failure = StateError('refresh failed');
      await provider.refreshStatus();
      await tester.pump();
      expect(find.text('Plan: Premium'), findsOneWidget);
      expect(find.textContaining('refresh failed'), findsOneWidget);

      provider.clearAllData();
      await tester.pump();
      expect(find.text('Plan unavailable'), findsOneWidget);
      expect(find.text('Plan: Free'), findsNothing);
      provider.dispose();
    });

    testWidgets('opens the account deletion flow from Settings',
        (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: StubAuthProvider(),
          child: const MaterialApp(home: Settings()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete account'));
      await tester.pumpAndSettle();

      expect(find.text('Delete your account'), findsOneWidget);
      expect(
        find.textContaining('Copies already posted to Telegram'),
        findsOneWidget,
      );
    });

    testWidgets('shows the store version and build number', (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: StubAuthProvider(),
          child: const MaterialApp(home: Settings()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();

      expect(find.text('Version: 2.0.0 (101) · ${AppConfig.version}'),
          findsOneWidget);
    });

    testWidgets('keeps the timezone control usable on narrow screens',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: StubAuthProvider(),
          child: const MaterialApp(home: Settings()),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Timezone'), findsOneWidget);
      expect(find.byType(DropdownButton<String>), findsOneWidget);
    });

    testWidgets('launches contact services and closes only after success',
        (tester) async {
      final launchedUrls = <String>[];
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: StubAuthProvider(),
          child: MaterialApp(
            home: Settings(
              urlLauncher: (url, mode) async {
                launchedUrls.add(url);
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contact Us'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GitHub Repository'));
      await tester.pumpAndSettle();

      expect(launchedUrls, contains('https://github.com/shukebeta/HappyNotes'));
      expect(find.text('GitHub Repository'), findsNothing);
    });

    testWidgets('keeps contact sheet open when launch returns false',
        (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: StubAuthProvider(),
          child: MaterialApp(
            home: Settings(urlLauncher: (_, __) async => false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contact Us'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GitHub Repository'));
      await tester.pump();

      expect(find.textContaining('Could not launch GitHub'), findsOneWidget);
      expect(find.text('GitHub Repository'), findsOneWidget);
    });

    testWidgets('keeps contact sheet open when launch throws', (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: StubAuthProvider(),
          child: MaterialApp(
            home: Settings(
              urlLauncher: (_, __) async => throw StateError('blocked'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contact Us'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Telegram Support'));
      await tester.pump();

      expect(find.textContaining('Could not launch Telegram'), findsOneWidget);
      expect(find.text('Telegram Support'), findsOneWidget);
    });

    testWidgets('logs out without showing a confirmation dialog',
        (tester) async {
      final authProvider = StubAuthProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: authProvider,
          child: const MaterialApp(home: Settings()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Logout'));
      await tester.pumpAndSettle();

      expect(authProvider.logoutCalls, 1);
      expect(find.byType(AlertDialog), findsNothing);
    });
  });
}
