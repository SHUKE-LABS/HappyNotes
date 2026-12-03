import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/apis/ember_user_account_api.dart';
import 'package:happy_notes/entities/ember_user_account.dart';
import 'package:happy_notes/screens/settings/add_ember_account.dart';
import 'package:happy_notes/screens/settings/ember_sync_settings_controller.dart';
import 'package:happy_notes/services/ember_user_account_service.dart';

import '../test_helpers/seq_logger_setup.dart';

class StubEmberSyncSettingsController extends EmberSyncSettingsController {
  StubEmberSyncSettingsController()
      : super(
          emberUserAccountService: EmberUserAccountService(
            emberUserAccountApi: EmberUserAccountApi(dio: Dio()),
          ),
        );

  String? addedApiKey;
  int? addedSyncType;

  @override
  Future<bool> add(
    BuildContext context,
    String apiKey, {
    int syncType = EmberUserAccount.publicOnlySyncType,
  }) async {
    addedApiKey = apiKey;
    addedSyncType = syncType;
    return true;
  }
}

void main() {
  late StubEmberSyncSettingsController controller;

  setUp(() async {
    setupSeqLoggerForTesting();
    await GetIt.instance.reset();
    controller = StubEmberSyncSettingsController();
    GetIt.instance.registerSingleton<EmberSyncSettingsController>(controller);
  });

  tearDown(() async {
    await GetIt.instance.reset();
  });

  testWidgets('API key field is obscured', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AddEmberAccount()));

    final apiKeyField = find.widgetWithText(TextFormField, 'Ember API Key');
    final editableText = tester.widget<EditableText>(
      find.descendant(of: apiKeyField, matching: find.byType(EditableText)),
    );
    expect(editableText.obscureText, isTrue);
  });

  testWidgets('shows API key setup controls without an Ember URL',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AddEmberAccount()));

    expect(find.widgetWithText(TextFormField, 'Ember URL'), findsNothing);
    expect(find.text(EmberUserAccount.publicOnlySyncTypeLabel), findsOneWidget);
    expect(find.text(EmberUserAccount.tagEmberOnlySyncTypeLabel), findsNothing);
    expect(find.text('Get an API key'), findsOneWidget);
  });

  testWidgets('save submits the API key and selected sync mode',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AddEmberAccount()));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Ember API Key'),
      ' secret-key ',
    );

    await tester.tap(find.text(EmberUserAccount.publicOnlySyncTypeLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text(EmberUserAccount.tagEmberOnlySyncTypeLabel));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pump();

    expect(controller.addedApiKey, 'secret-key');
    expect(controller.addedSyncType, EmberUserAccount.tagEmberOnlySyncType);
  });

  testWidgets('required fields show validation messages', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AddEmberAccount()));

    await tester.tap(find.text('Save'));
    await tester.pump();

    expect(find.text('Ember API Key is required'), findsOneWidget);
    expect(controller.addedApiKey, isNull);
  });
}
