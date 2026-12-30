import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/apis/fanfou_user_account_api.dart';
import 'package:happy_notes/apis/mastodon_user_account_api.dart';
import 'package:happy_notes/entities/fanfou_user_account.dart';
import 'package:happy_notes/entities/mastodon_user_account.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/screens/settings/fanfou_sync_settings.dart';
import 'package:happy_notes/screens/settings/fanfou_sync_settings_controller.dart';
import 'package:happy_notes/screens/settings/mastodon_sync_settings.dart';
import 'package:happy_notes/screens/settings/mastodon_sync_settings_controller.dart';
import 'package:happy_notes/services/fanfou_user_account_service.dart';
import 'package:happy_notes/services/mastodon_user_account_service.dart';

import '../test_helpers/seq_logger_setup.dart';

/// The server side of one account: what it stores, and what the app sent to it.
class _Server {
  _Server(this.storedSyncType, {this.failSaves = false});

  int storedSyncType;
  final bool failSaves;
  final List<int> sent = [];

  void save(int syncType) {
    sent.add(syncType);
    if (failSaves) throw ApiException({'successful': false, 'errorCode': 1, 'message': 'server said no'});
    storedSyncType = syncType;
  }
}

class _MastodonService extends MastodonUserAccountService {
  _MastodonService(this.server) : super(mastodonUserAccountApi: MastodonUserAccountApi());

  final _Server server;

  @override
  Future<List<MastodonUserAccount>> getAll() async => [
        MastodonUserAccount(
          id: 7,
          instanceUrl: 'https://mastodon.social',
          scope: 'read',
          accessToken: 'token',
          tokenType: 'Bearer',
          syncType: server.storedSyncType,
          statusText: 'Normal',
        ),
      ];

  @override
  Future<void> setSyncType(MastodonUserAccount setting, int syncType) async {
    expect(setting.id, 7);
    server.save(syncType);
  }
}

class _FanfouService extends FanfouUserAccountService {
  _FanfouService(this.server) : super(fanfouUserAccountApi: FanfouUserAccountApi());

  final _Server server;

  @override
  Future<List<FanfouUserAccount>> getAll() async => [
        FanfouUserAccount(syncType: server.storedSyncType, fanfouUserId: 'shuke', statusText: 'Normal'),
      ];

  @override
  Future<void> setSyncType(int syncType) async => server.save(syncType);
}

Future<void> _pumpPage(WidgetTester tester, String service, _Server server, {String languageCode = 'en'}) async {
  final Widget page;
  if (service == 'Mastodon') {
    GetIt.instance.registerSingleton(
      MastodonSyncSettingsController(mastodonUserAccountService: _MastodonService(server)),
    );
    page = const MastodonSyncSettings();
  } else {
    GetIt.instance.registerSingleton(
      FanfouSyncSettingsController(fanfouUserAccountService: _FanfouService(server)),
    );
    page = const FanfouSyncSettings();
  }
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(languageCode),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}

Finder _rule(String label) => find.widgetWithText(SwitchListTile, label);

void _expectRules(WidgetTester tester, String service, {required bool public, required bool tag}) {
  expect(tester.widget<SwitchListTile>(_rule('Public Notes')).value, public, reason: 'public rule');
  expect(tester.widget<SwitchListTile>(_rule('Notes with tag $service')).value, tag, reason: 'tag rule');
}

void main() {
  setUp(() async {
    setupSeqLoggerForTesting();
    await GetIt.instance.reset();
  });

  tearDown(() => GetIt.instance.reset());

  for (final service in ['Mastodon', 'Fanfou']) {
    final tagRule = 'Notes with tag $service';

    group('$service sync rules', () {
      for (final (syncType, public, tag) in [
        (1, true, false),
        (2, true, false),
        (3, false, true),
        (4, true, true),
      ]) {
        testWidgets('show the state for the value $syncType', (tester) async {
          await _pumpPage(tester, service, _Server(syncType));
          _expectRules(tester, service, public: public, tag: tag);
        });
      }

      for (final (from, label, to) in [
        (1, tagRule, 4),
        (2, tagRule, 4),
        (3, 'Public Notes', 4),
        (4, tagRule, 2),
        (4, 'Public Notes', 3),
      ]) {
        testWidgets('a tap on "$label" changes $from to $to', (tester) async {
          final server = _Server(from);
          await _pumpPage(tester, service, server);

          await tester.tap(_rule(label));
          await tester.pumpAndSettle();

          expect(server.sent, [to]);
          _expectRules(tester, service, public: to != 3, tag: to != 2);
        });
      }

      for (final (syncType, label) in [(1, 'Public Notes'), (2, 'Public Notes'), (3, tagRule)]) {
        testWidgets('the only rule that is on for $syncType cannot be switched off', (tester) async {
          final server = _Server(syncType);
          await _pumpPage(tester, service, server);

          await tester.tap(_rule(label));
          await tester.pumpAndSettle();

          expect(server.sent, isEmpty);
          _expectRules(tester, service, public: syncType != 3, tag: syncType == 3);
        });
      }

      testWidgets('return to the stored state when saving fails', (tester) async {
        final server = _Server(2, failSaves: true);
        await _pumpPage(tester, service, server);

        await tester.tap(_rule(tagRule));
        await tester.pumpAndSettle();

        expect(server.sent, [4]);
        _expectRules(tester, service, public: true, tag: false);
        expect(find.textContaining('Failed to save settings'), findsOneWidget);
        expect(find.textContaining('server said no'), findsOneWidget);
      });
    });
  }

  for (final (service, languageCode, hint) in [
    ('Mastodon', 'en', 'A private note with this tag is posted too, and everyone on Mastodon can read it.'),
    ('Mastodon', 'zh', '带此标签的私密笔记也会发布，Mastodon 上所有人都能看到。'),
    ('Fanfou', 'en', 'A private note with this tag is posted too.'),
    ('Fanfou', 'zh', '带此标签的私密笔记也会发布。'),
  ]) {
    testWidgets('$service says in $languageCode that a private tagged note is posted', (tester) async {
      await _pumpPage(tester, service, _Server(2), languageCode: languageCode);
      expect(find.text(hint), findsOneWidget);
    });
  }
}
