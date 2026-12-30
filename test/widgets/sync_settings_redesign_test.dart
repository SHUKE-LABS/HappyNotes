import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/apis/ember_user_account_api.dart';
import 'package:happy_notes/apis/fanfou_user_account_api.dart';
import 'package:happy_notes/apis/mastodon_application_api.dart';
import 'package:happy_notes/apis/mastodon_user_account_api.dart';
import 'package:happy_notes/apis/telegram_settings_api.dart';
import 'package:happy_notes/entities/ember_user_account.dart';
import 'package:happy_notes/entities/fanfou_user_account.dart';
import 'package:happy_notes/entities/mastodon_user_account.dart';
import 'package:happy_notes/entities/telegram_settings.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/screens/settings/add_fanfou_user_account.dart';
import 'package:happy_notes/screens/settings/add_mastodon_user_account.dart';
import 'package:happy_notes/screens/settings/ember_sync_settings.dart';
import 'package:happy_notes/screens/settings/ember_sync_settings_controller.dart';
import 'package:happy_notes/screens/settings/fanfou_sync_settings.dart';
import 'package:happy_notes/screens/settings/fanfou_sync_settings_controller.dart';
import 'package:happy_notes/screens/settings/mastodon_sync_settings.dart';
import 'package:happy_notes/screens/settings/mastodon_sync_settings_controller.dart';
import 'package:happy_notes/screens/settings/telegram_sync_settings.dart';
import 'package:happy_notes/screens/settings/telegram_sync_settings_controller.dart';
import 'package:happy_notes/services/ember_user_account_service.dart';
import 'package:happy_notes/services/fanfou_service.dart';
import 'package:happy_notes/services/fanfou_user_account_service.dart';
import 'package:happy_notes/services/mastodon_application_service.dart';
import 'package:happy_notes/services/mastodon_service.dart';
import 'package:happy_notes/services/mastodon_user_account_service.dart';
import 'package:happy_notes/services/telegram_settings_service.dart';
import 'package:happy_notes/screens/subscription/subscription_paywall.dart';
import 'package:happy_notes/utils/open_auth_url.dart';

import '../test_helpers/seq_logger_setup.dart';

final _entitlementError = ApiException({
  'successful': false,
  'errorCode': 110,
  'message': 'subscription required',
});

TelegramSettings _telegramSetting({String status = 'Disabled'}) => TelegramSettings(
      syncType: 3,
      syncValue: '',
      channelId: '-100123',
      channelName: 'Notes',
      tokenRemark: 'main',
      statusText: status,
    );

MastodonUserAccount _mastodonAccount({
  String status = 'Disabled',
  String instanceUrl = 'https://mastodon.social',
  int syncType = 2,
}) =>
    MastodonUserAccount(
      instanceUrl: instanceUrl,
      scope: 'read',
      accessToken: 'token',
      tokenType: 'Bearer',
      syncType: syncType,
      statusText: status,
    );

FanfouUserAccount _fanfouAccount({String status = 'Disabled'}) => FanfouUserAccount(
      syncType: 1,
      fanfouUserId: 'shuke',
      statusText: status,
    );

EmberUserAccount _emberAccount({String status = 'Disabled'}) => EmberUserAccount(
      id: 42,
      userId: 5,
      emberUrl: 'https://ember.example',
      apiKey: '****',
      status: status,
    );

class GateTelegramController extends TelegramSyncSettingsController {
  GateTelegramController(this.items)
      : super(
          telegramSettingService: TelegramSettingsService(telegramSettingsApi: TelegramSettingsApi()),
        ) {
    telegramSettings = items;
  }

  final List<TelegramSettings> items;
  bool deleteCalled = false;

  @override
  Future<void> getTelegramSettings(BuildContext context) async {
    telegramSettings = items;
  }

  @override
  Future<bool> activateTelegramSetting(TelegramSettings setting) async {
    throw _entitlementError;
  }

  @override
  Future<bool> disableTelegramSetting(TelegramSettings setting) async {
    throw _entitlementError;
  }

  @override
  Future<bool> deleteTelegramSetting(TelegramSettings setting) async {
    deleteCalled = true;
    return true;
  }
}

class GateMastodonController extends MastodonSyncSettingsController {
  GateMastodonController(this.items)
      : super(
          mastodonUserAccountService: MastodonUserAccountService(
            mastodonUserAccountApi: MastodonUserAccountApi(),
          ),
        ) {
    mastodonSettings = items;
  }

  final List<MastodonUserAccount> items;
  int loadCalls = 0;
  int nextSyncTypeCalls = 0;
  bool deleteCalled = false;

  @override
  Future<void> getMastodonSettings(BuildContext context) async {
    loadCalls++;
    mastodonSettings = items;
  }

  @override
  Future<bool> activateMastodonSetting(MastodonUserAccount setting) async {
    throw _entitlementError;
  }

  @override
  Future<void> nextSyncType(BuildContext context, MastodonUserAccount setting) async {
    nextSyncTypeCalls++;
  }

  @override
  Future<bool> deleteMastodonSetting(MastodonUserAccount setting) async {
    deleteCalled = true;
    return true;
  }
}

class GateFanfouController extends FanfouSyncSettingsController {
  GateFanfouController(this.items)
      : super(
          fanfouUserAccountService: FanfouUserAccountService(
            fanfouUserAccountApi: FanfouUserAccountApi(),
          ),
        ) {
    fanfouSettings = items;
  }

  final List<FanfouUserAccount> items;

  @override
  Future<void> getFanfouSettings(BuildContext context) async {
    fanfouSettings = items;
  }

  @override
  Future<bool> activateFanfouSetting() async {
    throw _entitlementError;
  }
}

class GateEmberService extends EmberUserAccountService {
  GateEmberService(this.items) : super(emberUserAccountApi: EmberUserAccountApi(dio: Dio()));

  final List<EmberUserAccount> items;

  @override
  Future<List<EmberUserAccount>> getAll() async => items;

  @override
  Future<bool> activate(int accountId) async {
    throw _entitlementError;
  }
}

class DeleteEmberService extends EmberUserAccountService {
  DeleteEmberService(this.items) : super(emberUserAccountApi: EmberUserAccountApi(dio: Dio()));

  final List<EmberUserAccount> items;
  bool deleteCalled = false;

  @override
  Future<List<EmberUserAccount>> getAll() async => items;

  @override
  Future<bool> delete(int accountId) async {
    deleteCalled = true;
    return true;
  }
}

class RecordingMastodonService extends MastodonService {
  RecordingMastodonService()
      : super(
          mastodonApplicationService: MastodonApplicationService(
            mastodonApplicationApi: MastodonApplicationApi(),
          ),
          mastodonUserAccountService: MastodonUserAccountService(
            mastodonUserAccountApi: MastodonUserAccountApi(),
          ),
        );

  String? receivedInstanceUrl;

  @override
  Future<List<MastodonUserAccount>> authorize(
    String instanceUrl,
    Future<void> Function(Uri url) openUrl,
  ) async {
    receivedInstanceUrl = instanceUrl;
    return [];
  }
}

class RecordingFanfouService extends FanfouService {
  RecordingFanfouService({this.error})
      : super(
          fanfouUserAccountService: FanfouUserAccountService(
            fanfouUserAccountApi: FanfouUserAccountApi(),
          ),
        );

  final Object? error;
  bool authorizeCalled = false;

  @override
  Future<List<FanfouUserAccount>> authorize(Future<void> Function(Uri url) openUrl) async {
    authorizeCalled = true;
    if (error != null) throw error!;
    return [];
  }
}

void main() {
  setUp(() async {
    setupSeqLoggerForTesting();
    await GetIt.instance.reset();
  });

  tearDown(() async {
    await GetIt.instance.reset();
  });

  test('normalizes Mastodon instance URLs without changing their host', () {
    expect(
      normalizeMastodonInstanceUrl(' MASTODON.SOCIAL/ '),
      'https://mastodon.social',
    );
    expect(
      normalizeMastodonInstanceUrl('HTTP://EXAMPLE.COM///'),
      'http://example.com',
    );
    expect(
      normalizeMastodonInstanceUrl('https://Example.com/'),
      'https://example.com',
    );
    expect(
      normalizeMastodonInstanceUrl('  https://mastodon.social  '),
      'https://mastodon.social',
    );
  });

  testWidgets('web auth dialog cancels without launching', (tester) async {
    var launched = false;
    Object? error;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () async {
                try {
                  await openAuthUrl(
                    context,
                    Uri.parse('https://example.com/oauth'),
                    isWeb: true,
                    launcher: (_) async {
                      launched = true;
                      return true;
                    },
                  );
                } catch (exception) {
                  error = exception;
                }
              },
              child: const Text('Authorize'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Authorize'));
    await tester.pumpAndSettle();
    expect(find.text('Continue in browser'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(error, isA<Exception>());
    expect(launched, isFalse);
  });

  testWidgets('web auth dialog launches from Open', (tester) async {
    var launchCount = 0;
    Object? error;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () async {
                try {
                  await openAuthUrl(
                    context,
                    Uri.parse('https://example.com/oauth'),
                    isWeb: true,
                    launcher: (_) async {
                      launchCount++;
                      return true;
                    },
                  );
                } catch (exception) {
                  error = exception;
                }
              },
              child: const Text('Authorize'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Authorize'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(launchCount, 1);
    expect(error, isNull);
    expect(find.text('Continue in browser'), findsNothing);
  });

  testWidgets('Telegram uses the entitlement gate for activation', (tester) async {
    GetIt.instance.registerSingleton<TelegramSyncSettingsController>(
      GateTelegramController([_telegramSetting()]),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: Size(800, 700)),
          child: TelegramSyncSettings(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Activate'));
    await tester.pumpAndSettle();

    expect(find.byType(SubscriptionPaywall), findsOneWidget);
  });

  testWidgets('Mastodon uses the entitlement gate for activation', (tester) async {
    GetIt.instance.registerSingleton<MastodonSyncSettingsController>(
      GateMastodonController([_mastodonAccount()]),
    );
    await tester.pumpWidget(const MaterialApp(home: MastodonSyncSettings()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Activate'));
    await tester.pumpAndSettle();

    expect(find.byType(SubscriptionPaywall), findsOneWidget);
  });

  testWidgets('Fanfou reports an entitlement error without opening a gate', (tester) async {
    GetIt.instance.registerSingleton<FanfouSyncSettingsController>(
      GateFanfouController([_fanfouAccount()]),
    );
    await tester.pumpWidget(const MaterialApp(home: FanfouSyncSettings()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Activate'));
    await tester.pumpAndSettle();

    expect(find.byType(SubscriptionPaywall), findsNothing);
    expect(find.textContaining('subscription required'), findsOneWidget);
  });

  for (final (languageCode, label) in [('en', 'All public notes'), ('zh', '全部公开笔记')]) {
    testWidgets('Fanfou labels the All option as public notes in $languageCode', (tester) async {
      GetIt.instance.registerSingleton<FanfouSyncSettingsController>(
        GateFanfouController([_fanfouAccount()]),
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(languageCode),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const FanfouSyncSettings(),
        ),
      );
      await tester.pumpAndSettle();

      final l10n = tester.element(find.byType(FanfouSyncSettings)).l10n;
      expect(find.text(label), findsOneWidget);
      expect(find.text(l10n.allNotes), findsNothing);
    });
  }

  testWidgets('Fanfou add shows its description and handles authorization errors', (tester) async {
    final service = RecordingFanfouService(error: _entitlementError);
    await tester.pumpWidget(
      MaterialApp(
        home: AddFanfouUserAccount(service: service),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Authorize Happy Notes to post to your Fanfou (饭否) account. '
        'A browser will open for you to log in and approve access; return here once done.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Authorize'));
    await tester.pumpAndSettle();

    expect(service.authorizeCalled, isTrue);
    expect(find.byType(SubscriptionPaywall), findsNothing);
    expect(find.textContaining('subscription required'), findsOneWidget);
  });

  testWidgets('Ember uses the entitlement gate for activation', (tester) async {
    GetIt.instance.registerSingleton<EmberSyncSettingsController>(
      EmberSyncSettingsController(
        emberUserAccountService: GateEmberService([_emberAccount()]),
      ),
    );
    await tester.pumpWidget(const MaterialApp(home: EmberSyncSettings()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Activate'));
    await tester.pumpAndSettle();

    expect(find.byType(SubscriptionPaywall), findsOneWidget);
  });

  testWidgets('sync action labels remain visible at 600px and above', (tester) async {
    GetIt.instance.registerSingleton<TelegramSyncSettingsController>(
      GateTelegramController([_telegramSetting(status: 'Normal')]),
    );
    await tester.binding.setSurfaceSize(const Size(800, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: Size(800, 700)),
          child: TelegramSyncSettings(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Disable'), findsOneWidget);
  });

  testWidgets('sync action labels collapse below 600px', (tester) async {
    GetIt.instance.registerSingleton<TelegramSyncSettingsController>(
      GateTelegramController([_telegramSetting(status: 'Normal')]),
    );
    await tester.binding.setSurfaceSize(const Size(400, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: Size(400, 700)),
          child: TelegramSyncSettings(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Disable'), findsNothing);
    expect(find.byIcon(Icons.pause), findsOneWidget);
  });

  testWidgets('Telegram shows the untested pill and Test action only when untested', (tester) async {
    GetIt.instance.registerSingleton<TelegramSyncSettingsController>(
      GateTelegramController([
        _telegramSetting(status: 'Created'),
        _telegramSetting(status: 'Normal'),
      ]),
    );
    await tester.pumpWidget(const MaterialApp(home: TelegramSyncSettings()));
    await tester.pumpAndSettle();

    expect(find.text('Untested'), findsOneWidget);
    expect(find.text('Test'), findsOneWidget);
  });

  testWidgets('Ember delete waits for confirmation', (tester) async {
    final service = DeleteEmberService([_emberAccount(status: 'Normal')]);
    GetIt.instance.registerSingleton<EmberSyncSettingsController>(
      EmberSyncSettingsController(emberUserAccountService: service),
    );
    await tester.pumpWidget(const MaterialApp(home: EmberSyncSettings()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Are you sure?'), findsOneWidget);
    expect(service.deleteCalled, isFalse);

    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(service.deleteCalled, isTrue);
  });

  testWidgets('Telegram delete waits for confirmation', (tester) async {
    final controller = GateTelegramController([_telegramSetting(status: 'Normal')]);
    GetIt.instance.registerSingleton<TelegramSyncSettingsController>(controller);
    await tester.pumpWidget(const MaterialApp(home: TelegramSyncSettings()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Are you sure?'), findsOneWidget);
    expect(controller.deleteCalled, isFalse);

    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(controller.deleteCalled, isTrue);
  });

  for (final (languageCode, syncType, label) in [
    ('en', 1, 'Public note only'),
    ('en', 2, 'Public note only'),
    ('en', 3, 'Note with tag Mastodon only'),
    ('zh', 1, '仅公开笔记'),
    ('zh', 2, '仅公开笔记'),
    ('zh', 3, '仅包含 Mastodon 标签的笔记'),
  ]) {
    testWidgets('Mastodon never offers all notes for sync type $syncType in $languageCode', (tester) async {
      GetIt.instance.registerSingleton<MastodonSyncSettingsController>(
        GateMastodonController([_mastodonAccount(syncType: syncType)]),
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(languageCode),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const MastodonSyncSettings(),
        ),
      );
      await tester.pumpAndSettle();

      final l10n = tester.element(find.byType(MastodonSyncSettings)).l10n;
      expect(find.text(label), findsOneWidget);
      expect(find.text(l10n.allNotes), findsNothing);
    });
  }

  testWidgets('Mastodon cycles sync type and reloads after the action', (tester) async {
    final controller = GateMastodonController([_mastodonAccount()]);
    GetIt.instance.registerSingleton<MastodonSyncSettingsController>(controller);
    await tester.pumpWidget(const MaterialApp(home: MastodonSyncSettings()));
    await tester.pumpAndSettle();
    final initialLoadCalls = controller.loadCalls;

    await tester.tap(find.text('Public note only'));
    await tester.pumpAndSettle();

    expect(controller.nextSyncTypeCalls, 1);
    expect(controller.loadCalls, initialLoadCalls + 1);
  });

  testWidgets('Mastodon delete waits for confirmation', (tester) async {
    final controller = GateMastodonController([_mastodonAccount(status: 'Normal')]);
    GetIt.instance.registerSingleton<MastodonSyncSettingsController>(controller);
    await tester.pumpWidget(const MaterialApp(home: MastodonSyncSettings()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Are you sure?'), findsOneWidget);
    expect(controller.deleteCalled, isFalse);

    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(controller.deleteCalled, isTrue);
  });

  testWidgets('Mastodon authorization receives the normalized URL', (tester) async {
    final service = RecordingMastodonService();
    await tester.pumpWidget(
      MaterialApp(
        home: AddMastodonUserAccount(service: service),
      ),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Mastodon Instance URL'),
      ' HTTP://EXAMPLE.COM/// ',
    );
    await tester.tap(find.text('Authorize'));
    await tester.pumpAndSettle();

    expect(service.receivedInstanceUrl, 'http://example.com');
  });

  testWidgets('Mastodon add keeps the default instance URL', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AddMastodonUserAccount(
          setting: _mastodonAccount(instanceUrl: 'https://old.example'),
          service: RecordingMastodonService(),
        ),
      ),
    );

    final field = tester.widget<TextFormField>(find.byType(TextFormField));
    expect(field.controller?.text, 'https://mastodon.social');
  });
}
