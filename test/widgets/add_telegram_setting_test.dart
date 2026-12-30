import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/apis/telegram_settings_api.dart';
import 'package:happy_notes/entities/telegram_settings.dart';
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/screens/settings/add_telegram_setting.dart';
import 'package:happy_notes/screens/settings/telegram_sync_settings_controller.dart';
import 'package:happy_notes/services/telegram_settings_service.dart';
import 'package:happy_notes/theme/happy_theme.dart';

import '../test_helpers/seq_logger_setup.dart';

/// Stub controller: records calls and never touches the network.
class StubTelegramSyncSettingsController extends TelegramSyncSettingsController {
  StubTelegramSyncSettingsController()
      : super(
          telegramSettingService: TelegramSettingsService(telegramSettingsApi: TelegramSettingsApi()),
        );

  final List<TelegramSettings> added = [];
  bool get addCalled => added.isNotEmpty;
  bool testCalled = false;
  bool testResult = true;

  @override
  Future<bool> addTelegramSetting(TelegramSettings setting) async {
    added.add(setting);
    return true;
  }

  @override
  Future<bool> testTelegramSetting(BuildContext context, TelegramSettings setting) async {
    testCalled = true;
    return testResult;
  }
}

void main() {
  late StubTelegramSyncSettingsController stub;

  setUp(() async {
    setupSeqLoggerForTesting();
    await GetIt.instance.reset();
    stub = StubTelegramSyncSettingsController();
    GetIt.instance.registerSingleton<TelegramSyncSettingsController>(stub);
  });

  tearDown(() async {
    await GetIt.instance.reset();
  });

  // Note: while the reminder dialog is open, _saveSetting is still awaiting it,
  // so the save-button spinner (CircularProgressIndicator) is still animating.
  // pumpAndSettle would time out on that perpetual animation — pump fixed
  // durations instead.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> fillAndSave(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: AddTelegramSetting()));
    await tester.enterText(find.widgetWithText(TextFormField, 'Channel ID'), '-100123');
    await tester.enterText(find.widgetWithText(TextFormField, 'Channel Name'), 'My Channel');
    await tester.enterText(find.widgetWithText(TextFormField, 'Telegram Bot Token'), 'token');
    await tester.enterText(find.widgetWithText(TextFormField, 'Token Remark'), 'remark');
    await tester.tap(find.text('Save Settings'));
    await settle(tester);
  }

  testWidgets('save shows a non-blocking test reminder', (tester) async {
    await fillAndSave(tester);

    expect(stub.addCalled, isTrue);
    expect(find.text('Test now'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
  });

  testWidgets('choosing Later dismisses without testing', (tester) async {
    await fillAndSave(tester);

    await tester.tap(find.text('Later'));
    await settle(tester);

    expect(stub.testCalled, isFalse);
    // Dialog dismissed; the setting stays saved (save was never blocked).
    expect(find.text('Test now'), findsNothing);
  });

  testWidgets('choosing Test now runs the test flow', (tester) async {
    await fillAndSave(tester);

    await tester.tap(find.text('Test now'));
    await settle(tester);

    expect(stub.testCalled, isTrue);
    expect(find.text('Test now'), findsNothing);
  });

  testWidgets('tag-based sync requires a tag before saving', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AddTelegramSetting()));

    await tester.tap(find.text('All Notes (Public + Private)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notes with Specific Tag'));
    await tester.pump();
    await tester.ensureVisible(find.text('Save Settings'));
    await tester.tap(find.text('Save Settings'));
    await tester.pump();

    expect(find.text('Tag is required for tag-based sync'), findsOneWidget);
    expect(stub.addCalled, isFalse);
  });

  group('private notes to a public channel', () {
    const privateNotes = 'Private Notes';
    const allNotes = 'All Notes (Public + Private)';
    const warningTitle = 'Send private notes to a public channel?';

    Future<void> fillForm(
      WidgetTester tester, {
      required String channelId,
      String source = allNotes,
      ThemeData? theme,
    }) async {
      await tester.pumpWidget(MaterialApp(theme: theme, home: const AddTelegramSetting()));
      if (source != allNotes) {
        await tester.tap(find.text(allNotes));
        await tester.pumpAndSettle();
        await tester.tap(find.text(source).last);
        await tester.pumpAndSettle();
      }
      if (source == 'Notes with Specific Tag') {
        await tester.enterText(find.widgetWithText(TextFormField, 'Tag'), 'work');
      }
      await tester.enterText(find.widgetWithText(TextFormField, 'Channel ID'), channelId);
      await tester.enterText(find.widgetWithText(TextFormField, 'Channel Name'), 'My Channel');
      await tester.enterText(find.widgetWithText(TextFormField, 'Telegram Bot Token'), 'token');
      await tester.enterText(find.widgetWithText(TextFormField, 'Token Remark'), 'remark');
    }

    Future<void> tapSave(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Save Settings'));
      await tester.tap(find.text('Save Settings'));
      await settle(tester);
    }

    for (final source in [privateNotes, allNotes]) {
      for (final channelId in ['@name', '  @name ']) {
        testWidgets('warns before saving "$channelId" with $source', (tester) async {
          await fillForm(tester, channelId: channelId, source: source);
          await tapSave(tester);

          expect(find.text(warningTitle), findsOneWidget);
          expect(
            find.text(
              '@name is a public channel that anyone can read. '
              'Once you save, your private notes will be posted there too.',
            ),
            findsOneWidget,
          );
          expect(stub.addCalled, isFalse);
        });
      }
    }

    final goBackActions = <String, Future<void> Function(WidgetTester)>{
      'Go back': (tester) => tester.tap(find.text('Go back')),
      'a tap outside': (tester) => tester.tapAt(const Offset(5, 5)),
      'the system back button': (tester) async {
        await tester.binding.handlePopRoute();
      },
    };
    goBackActions.forEach((name, goBack) {
      testWidgets('$name sends nothing and keeps the form', (tester) async {
        await fillForm(tester, channelId: '@name', source: privateNotes);
        await tapSave(tester);
        expect(find.text(warningTitle), findsOneWidget);

        await goBack(tester);
        await tester.pumpAndSettle();

        expect(find.text(warningTitle), findsNothing);
        expect(stub.addCalled, isFalse);
        expect(find.text(privateNotes), findsOneWidget);
        for (final typed in ['@name', 'My Channel', 'token', 'remark']) {
          expect(find.widgetWithText(TextFormField, typed), findsOneWidget);
        }
      });
    });

    testWidgets('Send them anyway saves once and then offers the test', (tester) async {
      await fillForm(tester, channelId: ' @name ');
      await tapSave(tester);
      await tester.tap(find.text('Send them anyway'));
      await settle(tester);

      expect(stub.added.single.channelId, '@name');
      expect(stub.added.single.syncType, 3);
      expect(find.text(warningTitle), findsNothing);

      await tester.tap(find.text('Test now'));
      await settle(tester);
      expect(stub.testCalled, isTrue);
    });

    for (final (channelId, source) in [
      ('-1001234567890', privateNotes),
      ('-1001234567890', allNotes),
      ('@name', 'Public Notes'),
      ('@name', 'Notes with Specific Tag'),
    ]) {
      testWidgets('saves $channelId with $source without a warning', (tester) async {
        await fillForm(tester, channelId: channelId, source: source);
        await tapSave(tester);

        expect(find.text(warningTitle), findsNothing);
        expect(stub.added.single.channelId, channelId);
      });
    }

    for (final (name, theme) in [('light', HappyTheme.light()), ('dark', HappyTheme.dark())]) {
      testWidgets('Go back is the emphasised button in the $name theme', (tester) async {
        await fillForm(tester, channelId: '@name', theme: theme);
        await tapSave(tester);

        expect(find.widgetWithText(FilledButton, 'Go back'), findsOneWidget);
        expect(find.widgetWithText(TextButton, 'Send them anyway'), findsOneWidget);
        final button = tester.widget<Material>(
          find.descendant(of: find.widgetWithText(FilledButton, 'Go back'), matching: find.byType(Material)),
        );
        expect(button.color, theme.colorScheme.primary);
      });
    }

    test('has the agreed Chinese text', () async {
      final zh = await AppLocalizations.delegate.load(const Locale('zh'));

      expect(zh.publicChannelWarningTitle, '把私密笔记发到公开频道？');
      expect(zh.publicChannelWarningBody('@name'), '@name 是公开频道，任何人都能看到。保存后，你的私密笔记也会发到那里。');
      expect(zh.goBack, '返回修改');
      expect(zh.sendPrivateNotesAnyway, '仍要发送');
    });
  });
}
