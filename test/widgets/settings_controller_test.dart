import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/apis/user_settings_api.dart';
import 'package:happy_notes/screens/settings/settings_controller.dart';
import 'package:happy_notes/services/account_service.dart';
import 'package:happy_notes/services/user_settings_service.dart';
import 'package:happy_notes/utils/token_utils.dart';

class _FailingUserSettingsService extends UserSettingsService {
  _FailingUserSettingsService() : super(userSettingsApi: UserSettingsApi());

  @override
  Future<bool> upsert(String settingName, String settingValue) async {
    throw StateError('save failed');
  }
}

void main() {
  testWidgets('shows a snackbar when saving a setting fails', (tester) async {
    final userSettingsService = _FailingUserSettingsService();
    final controller = SettingsController(
      accountService: AccountService(
        accountApi: AccountApi(),
        userSettingsService: userSettingsService,
        tokenUtils: TokenUtils(),
      ),
      userSettingsService: userSettingsService,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => controller.save(context, 'pageSize', '20'),
              child: const Text('Save setting'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Save setting'));
    await tester.pump();

    expect(find.textContaining('save failed'), findsOneWidget);
  });
}
