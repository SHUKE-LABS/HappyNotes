import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:dio/dio.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/apis/entitlement_api.dart';
import 'package:happy_notes/apis/fanfou_user_account_api.dart';
import 'package:happy_notes/apis/mastodon_user_account_api.dart';
import 'package:happy_notes/apis/user_settings_api.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/entities/entitlement_status.dart';
import 'package:happy_notes/entities/fanfou_user_account.dart';
import 'package:happy_notes/entities/mastodon_user_account.dart';
import 'package:happy_notes/entities/user.dart';
import 'package:happy_notes/entities/user_settings.dart';
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/providers/entitlement_provider.dart';
import 'package:happy_notes/providers/locale_provider.dart';
import 'package:happy_notes/providers/theme_mode_provider.dart';
import 'package:happy_notes/providers/trash_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/import/import_page.dart';
import 'package:happy_notes/screens/settings/export_notes_page.dart';
import 'package:happy_notes/screens/settings/profile_controller.dart';
import 'package:happy_notes/screens/settings/profile_page.dart';
import 'package:happy_notes/screens/settings/settings_controller.dart';
import 'package:happy_notes/screens/settings/settings.dart';
import 'package:happy_notes/screens/subscription/subscription_paywall.dart';
import 'package:happy_notes/screens/trash_bin/trash_bin_page.dart';
import 'package:happy_notes/services/account_service.dart';
import 'package:happy_notes/services/entitlement_service.dart';
import 'package:happy_notes/services/fanfou_user_account_service.dart';
import 'package:happy_notes/services/mastodon_user_account_service.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/services/subscription_service.dart';
import 'package:happy_notes/services/user_settings_service.dart';
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:happy_notes/utils/app_route.dart';
import 'package:happy_notes/utils/token_utils.dart';
import 'package:happy_notes/widgets/entitlement_status_card.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher_string.dart';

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
  String? get sessionError => null;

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
  Future<bool> signInWithApple({
    required String identityToken,
    required String authorizationCode,
  }) async =>
      false;

  @override
  Future<void> changePassword(
      String currentPassword, String newPassword) async {}

  @override
  Future<bool> deleteAccount({String? password}) async => false;

  @override
  Future<void> logout() async {
    logoutCalls++;
  }

  @override
  Future<void> retryAuth() async {}
}

class _AuthenticatedAuthProvider extends StubAuthProvider {
  @override
  bool get isAuthenticated => true;
}

class _FakeAccountApi extends AccountApi {
  _FakeAccountApi({required this.user}) : super(dio: Dio());

  User user;
  int getMyInformationCalls = 0;
  int sendVerificationEmailCalls = 0;
  Completer<User>? getMyInformationCompleter;
  Object? sendVerificationEmailError;

  @override
  Future<User> getMyInformation() async {
    getMyInformationCalls++;
    final completer = getMyInformationCompleter;
    if (completer != null) return completer.future;
    return user;
  }

  @override
  Future<void> sendVerificationEmail() async {
    sendVerificationEmailCalls++;
    final error = sendVerificationEmailError;
    if (error != null) throw error;
  }
}

class _NoFanfouAccounts extends FanfouUserAccountService {
  _NoFanfouAccounts() : super(fanfouUserAccountApi: FanfouUserAccountApi());

  @override
  Future<List<FanfouUserAccount>> getAll() async => const [];
}

class _NoMastodonAccounts extends MastodonUserAccountService {
  _NoMastodonAccounts()
      : super(mastodonUserAccountApi: MastodonUserAccountApi());

  @override
  Future<List<MastodonUserAccount>> getAll() async => const [];
}

class _RecordingSettingsController extends SettingsController {
  _RecordingSettingsController()
      : super(
          accountService: AccountService(
            accountApi: AccountApi(),
            userSettingsService:
                UserSettingsService(userSettingsApi: UserSettingsApi()),
            tokenUtils: TokenUtils(),
          ),
          userSettingsService:
              UserSettingsService(userSettingsApi: UserSettingsApi()),
        );

  final List<MapEntry<String, String>> saves = [];

  @override
  Future<bool> save(
      BuildContext context, String settingName, String settingValue) async {
    saves.add(MapEntry(settingName, settingValue));
    return true;
  }
}

class _RecordingLocaleProvider extends LocaleProvider {
  final List<Locale> changedLocales = [];
  int resetCalls = 0;

  @override
  Future<void> changeLocale(Locale locale) async {
    changedLocales.add(locale);
  }

  @override
  Future<void> resetToSystemLocale() async {
    resetCalls++;
  }
}

class _FakeTrashProvider extends TrashProvider {
  _FakeTrashProvider() : super(NotesService());

  @override
  Future<void> navigateToPage(int pageNumber) async {}
}

class _FakeProfileController extends ProfileController {
  _FakeProfileController() : super();

  @override
  Future<void> fetchUserInfo() async {}

  @override
  User? get currentUser => null;

  @override
  bool get isLoading => false;

  @override
  String? get errorMessage => null;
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

Widget _settingsHarness({
  AuthProvider? authProvider,
  AccountApi? accountApi,
  EntitlementProvider? entitlementProvider,
  LocaleProvider? localeProvider,
  ThemeModeProvider? themeModeProvider,
  TrashProvider? trashProvider,
  ProfileController? profileController,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(
        value: authProvider ?? StubAuthProvider(),
      ),
      if (entitlementProvider != null)
        ChangeNotifierProvider<EntitlementProvider>.value(
          value: entitlementProvider,
        ),
      if (localeProvider != null)
        ChangeNotifierProvider<LocaleProvider>.value(value: localeProvider),
      if (themeModeProvider != null)
        ChangeNotifierProvider<ThemeModeProvider>.value(
          value: themeModeProvider,
        ),
      if (trashProvider != null)
        ChangeNotifierProvider<TrashProvider>.value(value: trashProvider),
    ],
    child: Builder(
      builder: (context) {
        final themeModeProvider = context.watch<ThemeModeProvider?>();
        final themeMode = themeModeProvider?.themeMode ?? ThemeMode.system;
        return MaterialApp(
          theme: HappyTheme.light(),
          darkTheme: HappyTheme.dark(),
          themeMode: themeMode,
          home: Settings(
            accountApi: accountApi,
            profileController: profileController,
          ),
        );
      },
    ),
  );
}

User _settingsUser({required bool emailVerified}) {
  return User(
    username: 'shuke',
    email: 'shuke@example.com',
    emailVerified: emailVerified,
    createdAt: 0,
  );
}

void main() {
  group('Settings widget', () {
    setUp(() async {
      setupSeqLoggerForTesting();
      AppConfig.clearConfigOverrides();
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
      AppConfig.clearConfigOverrides();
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

    testWidgets('shows and sends verification email for unverified users',
        (tester) async {
      final api = _FakeAccountApi(
        user: _settingsUser(emailVerified: false),
      );
      await tester.pumpWidget(
        _settingsHarness(
          accountApi: api,
          authProvider: _AuthenticatedAuthProvider(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Verify email'), findsOneWidget);
      await tester.tap(find.text('Verify email'));
      await tester.pumpAndSettle();

      expect(api.getMyInformationCalls, 1);
      expect(api.sendVerificationEmailCalls, 1);
      expect(
        find.text('Verification email sent to shuke@example.com'),
        findsOneWidget,
      );
    });

    testWidgets('shows the API message when verification email fails',
        (tester) async {
      final api = _FakeAccountApi(
        user: _settingsUser(emailVerified: false),
      )..sendVerificationEmailError = DioException(
          requestOptions:
              RequestOptions(path: '/Account/SendVerificationEmail'),
          response: Response<dynamic>(
            requestOptions:
                RequestOptions(path: '/Account/SendVerificationEmail'),
            statusCode: 429,
            data: {
              'errorCode': 114,
              'message': 'Too many verification emails have been requested',
            },
          ));
      await tester.pumpWidget(
        _settingsHarness(
          accountApi: api,
          authProvider: _AuthenticatedAuthProvider(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Verify email'));
      await tester.pumpAndSettle();

      expect(api.sendVerificationEmailCalls, 1);
      expect(
        find.text('Too many verification emails have been requested'),
        findsOneWidget,
      );
      expect(find.textContaining('(114)'), findsNothing);
    });

    testWidgets('hides verification email for verified users', (tester) async {
      final api = _FakeAccountApi(
        user: _settingsUser(emailVerified: true),
      );
      await tester.pumpWidget(
        _settingsHarness(
          accountApi: api,
          authProvider: _AuthenticatedAuthProvider(),
        ),
      );
      await tester.pumpAndSettle();

      expect(api.getMyInformationCalls, 1);
      expect(find.text('Verify email'), findsNothing);
    });

    testWidgets('keeps settings entries in the approved order', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_settingsHarness());
      await tester.pumpAndSettle();

      final entries = <Finder>[
        find.text('Page Size'),
        find.text('App Language'),
        find.text('Theme'),
        find.text('Timezone'),
        find.text('Markdown'),
        find.text('Private by default'),
        find.text('Telegram Sync'),
        find.text('Mastodon Sync'),
        find.text('Fanfou Sync'),
        find.text('Ember Sync'),
        find.byType(EntitlementStatusCard),
        find.text('Trash Bin'),
        find.text('Delete account'),
        find.text('Contact Us'),
      ];
      final positions = entries.map((entry) => tester.getTopLeft(entry).dy);
      expect(
        positions.toList(),
        orderedEquals(positions.toList()..sort()),
      );
    });

    testWidgets('shows the profile affordance and opens Profile',
        (tester) async {
      await tester.pumpWidget(
        _settingsHarness(profileController: _FakeProfileController()),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.person), findsOneWidget);
      final profileButton = find.byTooltip('Profile');
      expect(profileButton, findsOneWidget);
      await tester.tap(profileButton);
      await tester.pumpAndSettle();

      expect(find.byType(ProfilePage), findsOneWidget);
    });

    testWidgets('shows the Profile affordance while profile loading fails',
        (tester) async {
      final api = _FakeAccountApi(user: _settingsUser(emailVerified: true))
        ..getMyInformationCompleter = Completer<User>();
      final profileController = _FakeProfileController();
      await tester.pumpWidget(
        _settingsHarness(
          accountApi: api,
          authProvider: _AuthenticatedAuthProvider(),
          profileController: profileController,
        ),
      );

      expect(find.byIcon(Icons.person), findsOneWidget);
      expect(find.byTooltip('Profile'), findsOneWidget);

      api.getMyInformationCompleter!.completeError(
        StateError('profile unavailable'),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.person), findsOneWidget);
      expect(find.byTooltip('Profile'), findsOneWidget);

      await tester.tap(find.byTooltip('Profile'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfilePage), findsOneWidget);
    });

    testWidgets('saves page size and switch changes and selects languages',
        (tester) async {
      final settingsController = _RecordingSettingsController();
      di.locator.unregister<SettingsController>();
      di.locator.registerSingleton<SettingsController>(settingsController);
      final localeProvider = _RecordingLocaleProvider();
      await tester.pumpWidget(
        _settingsHarness(localeProvider: localeProvider),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('30'));
      await tester.pumpAndSettle();
      expect(
        settingsController.saves.any(
          (save) => save.key == AppConstants.pageSize && save.value == '30',
        ),
        isTrue,
      );

      await tester.tap(find.byType(Switch).first);
      await tester.pump();
      expect(
        settingsController.saves.any(
          (save) =>
              save.key == AppConstants.markdownIsEnabled && save.value == '1',
        ),
        isTrue,
      );

      final languageDropdown = find.byWidgetPredicate(
        (widget) => widget is DropdownButton<Locale>,
      );
      await tester.tap(languageDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('English').last);
      await tester.pumpAndSettle();
      expect(localeProvider.changedLocales, contains(const Locale('en')));

      await tester.tap(languageDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('System language').last);
      await tester.pumpAndSettle();
      expect(localeProvider.resetCalls, 1);
    });

    testWidgets('applies the selected theme mode to the app theme',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final themeModeProvider = ThemeModeProvider();
      await themeModeProvider.initialize();

      await tester.pumpWidget(
        _settingsHarness(themeModeProvider: themeModeProvider),
      );
      await tester.pumpAndSettle();

      expect(themeModeProvider.themeMode, ThemeMode.system);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.system,
      );
      final settingsContext = tester.element(find.byType(Settings));
      expect(Theme.of(settingsContext).brightness, Brightness.light);

      await tester.tap(find.byType(DropdownButton<ThemeMode>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark').last);
      await tester.pumpAndSettle();

      expect(themeModeProvider.themeMode, ThemeMode.dark);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      expect(Theme.of(settingsContext).brightness, Brightness.dark);
      expect(HappyColors.of(settingsContext), HappyColors.dark);
    });

    testWidgets('opens the plan card and trash bin pages', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final trashProvider = _FakeTrashProvider();
      addTearDown(trashProvider.dispose);
      await tester.pumpWidget(
        _settingsHarness(trashProvider: trashProvider),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(EntitlementStatusCard));
      await tester.pumpAndSettle();
      expect(find.byType(SubscriptionPaywall), findsOneWidget);

      Navigator.of(tester.element(find.byType(SubscriptionPaywall))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trash Bin'));
      await tester.pumpAndSettle();
      expect(find.byType(TrashBinPage), findsOneWidget);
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
      final accountApi = _FakeAccountApi(
        user: _settingsUser(emailVerified: true),
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: StubAuthProvider(),
          child: MaterialApp(home: Settings(accountApi: accountApi)),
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

    testWidgets('shows the web app entry and launches both store badges',
        (tester) async {
      AppConfig.setConfigValues({
        AppConstants.googlePlayUrl: 'https://play.example/happynotes',
        AppConstants.appStoreUrl: 'https://apps.example/happynotes',
      });
      final launchedUrls = <String>[];

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: StubAuthProvider(),
          child: MaterialApp(
            home: Settings(
              isWeb: true,
              urlLauncher: (url, mode) async {
                launchedUrls.add(url);
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Get the app'),
        500,
        scrollable: find.byType(Scrollable),
      );
      await tester.tap(find.text('Get the app'));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Google Play'), findsOneWidget);
      expect(find.bySemanticsLabel('App Store'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Google Play'));
      await tester.pumpAndSettle();
      expect(launchedUrls, ['https://play.example/happynotes']);

      await tester.scrollUntilVisible(
        find.text('Get the app'),
        500,
        scrollable: find.byType(Scrollable),
      );
      await tester.tap(find.text('Get the app'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('App Store'));
      await tester.pumpAndSettle();

      expect(
        launchedUrls,
        [
          'https://play.example/happynotes',
          'https://apps.example/happynotes',
        ],
      );
    });

    for (final (platform, matcher) in [
      (TargetPlatform.windows, findsOneWidget),
      (TargetPlatform.android, findsNothing),
      (TargetPlatform.iOS, findsNothing),
    ]) {
      testWidgets('app sheet QR code in a ${platform.name} browser',
          (tester) async {
        // Short enough that the sheet has to scroll.
        tester.view.physicalSize = const Size(800, 320);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        AppConfig.setConfigValues({
          AppConstants.googlePlayUrl: 'https://play.example/happynotes',
          AppConstants.appStoreUrl: '',
        });

        await tester.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: StubAuthProvider(),
            child: MaterialApp(home: Settings(isWeb: true, platform: platform)),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Get the app'),
          200,
          scrollable: find.byType(Scrollable),
        );
        await tester.tap(find.text('Get the app'));
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel('Google Play'), findsOneWidget);
        expect(find.bySemanticsLabel('App Store'), findsNothing);
        expect(
          find.bySemanticsLabel('QR code for the HappyNotes download page'),
          matcher,
        );
      });
    }

    testWidgets('hides the app entry without URLs or on native builds',
        (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: StubAuthProvider(),
          child: const MaterialApp(home: Settings(isWeb: true)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Get the app'), findsNothing);
      expect(find.textContaining('unavailable'), findsNothing);

      AppConfig.setConfigValues({
        AppConstants.googlePlayUrl: 'https://play.example/happynotes',
        AppConstants.appStoreUrl: 'https://apps.example/happynotes',
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: StubAuthProvider(),
          child: const MaterialApp(home: Settings(isWeb: false)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Get the app'), findsNothing);
    });

    for (final (locale, title, description, noAccounts, failure) in const [
      (
        Locale('en'),
        'Import history',
        'Bring your past Fanfou or Mastodon posts into Happy Notes',
        'No linked Fanfou or Mastodon accounts',
        'Could not launch Import history',
      ),
      (
        Locale('zh'),
        '导入历史',
        '将你过去发布在饭否或 Mastodon 上的内容导入快乐笔记',
        '没有已关联的饭否或 Mastodon 账号',
        '无法打开 导入历史',
      ),
    ]) {
      group('import history entry in ${locale.languageCode}', () {
        /// Shows Settings above another page, so that a wrong pop is visible,
        /// and scrolls to the entry.
        Future<void> pumpEntry(
          WidgetTester tester, {
          required bool isWeb,
          required SettingsUrlLauncher urlLauncher,
        }) async {
          final navigatorKey = GlobalKey<NavigatorState>();
          await tester.pumpWidget(
            ChangeNotifierProvider<AuthProvider>.value(
              value: _AuthenticatedAuthProvider(),
              child: MaterialApp(
                navigatorKey: navigatorKey,
                locale: locale,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                onGenerateRoute: (settings) =>
                    generateAppRoute(settings, isWeb: isWeb),
                home: const Text('page below'),
              ),
            ),
          );
          navigatorKey.currentState!.push(
            MaterialPageRoute<void>(
              builder: (_) => Settings(
                isWeb: isWeb,
                urlLauncher: urlLauncher,
                accountApi:
                    _FakeAccountApi(user: _settingsUser(emailVerified: true)),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.text(title),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(find.text(title));
          await tester.pumpAndSettle();
        }

        testWidgets('opens the import page on the web, and back returns',
            (tester) async {
          di.locator
            ..unregister<FanfouUserAccountService>()
            ..registerSingleton<FanfouUserAccountService>(_NoFanfouAccounts())
            ..unregister<MastodonUserAccountService>()
            ..registerSingleton<MastodonUserAccountService>(
                _NoMastodonAccounts());
          final launchedUrls = <String>[];
          await pumpEntry(
            tester,
            isWeb: true,
            urlLauncher: (url, mode) async {
              launchedUrls.add(url);
              return true;
            },
          );
          expect(find.text(description), findsOneWidget);

          await tester.tap(find.text(title));
          await tester.pumpAndSettle();

          expect(find.byType(ImportPage), findsOneWidget);
          expect(find.text(noAccounts), findsOneWidget);
          expect(launchedUrls, isEmpty);

          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();

          expect(find.byType(ImportPage), findsNothing);
          expect(find.byType(Settings), findsOneWidget);
        });

        testWidgets('opens the configured web address elsewhere',
            (tester) async {
          AppConfig.setConfigValue(
              AppConstants.webBaseUrl, 'https://web.example');
          final launches = <(String, LaunchMode)>[];
          await pumpEntry(
            tester,
            isWeb: false,
            urlLauncher: (url, mode) async {
              launches.add((url, mode));
              return true;
            },
          );
          expect(find.text(description), findsOneWidget);

          await tester.tap(find.text(title));
          await tester.pumpAndSettle();

          expect(launches, [
            ('https://web.example/import', LaunchMode.externalApplication),
          ]);
          expect(find.byType(Settings), findsOneWidget);
          expect(find.byType(SnackBar), findsNothing);
        });

        for (final (name, launcher) in <(String, SettingsUrlLauncher)>[
          ('returns false', (_, __) async => false),
          ('throws', (_, __) async => throw StateError('blocked')),
        ]) {
          testWidgets('shows a message when the launch $name', (tester) async {
            await pumpEntry(tester, isWeb: false, urlLauncher: launcher);

            await tester.tap(find.text(title));
            await tester.pump();

            expect(find.textContaining(failure), findsOneWidget);
            expect(find.byType(Settings), findsOneWidget);
          });
        }
      });
    }

    for (final (locale, title, description) in const [
      (Locale('en'), 'Export my notes', 'Download all your notes as a ZIP file'),
      (Locale('zh'), '导出我的笔记', '将所有笔记下载为 ZIP 文件'),
    ]) {
      for (final plan in EntitlementPlan.values) {
        testWidgets(
            'the export entry opens its page on the ${plan.name} plan in ${locale.languageCode}',
            (tester) async {
          final entitlements =
              _provider(_FakeEntitlementService(result: _status(plan)));
          addTearDown(entitlements.dispose);
          await entitlements.refreshStatus();
          expect(entitlements.status?.plan, plan);
          await tester.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider<AuthProvider>.value(
                    value: _AuthenticatedAuthProvider()),
                ChangeNotifierProvider<EntitlementProvider?>.value(
                    value: entitlements),
              ],
              child: MaterialApp(
                locale: locale,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: Settings(
                  accountApi:
                      _FakeAccountApi(user: _settingsUser(emailVerified: true)),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(find.text(description), 200,
              scrollable: find.byType(Scrollable).first);
          await tester.ensureVisible(find.text(title));
          await tester.pumpAndSettle();

          await tester.tap(find.text(title));
          await tester.pumpAndSettle();

          expect(find.byType(ExportNotesPage), findsOneWidget);
        });
      }
    }

    test('the web address follows configuration, without a trailing slash', () {
      AppConfig.setConfigValue(
          AppConstants.webBaseUrl, ' https://web.example/ ');

      expect(AppConfig.webBaseUrl, 'https://web.example');
      expect(AppConfig.getProperty(AppConstants.webBaseUrl),
          'https://web.example');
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
