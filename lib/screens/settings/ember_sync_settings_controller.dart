import 'package:flutter/material.dart';

import '../../entities/ember_user_account.dart';
import '../../services/ember_user_account_service.dart';
import '../../services/entitlement_gate.dart';
import '../../utils/util.dart';
import '../../l10n/localizations.dart';

class EmberSyncSettingsController {
  final EmberUserAccountService _emberUserAccountService;
  List<EmberUserAccount> emberAccounts = [];

  EmberSyncSettingsController({
    required EmberUserAccountService emberUserAccountService,
  }) : _emberUserAccountService = emberUserAccountService;

  Future<bool> load(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      emberAccounts = await _emberUserAccountService.getAll();
      return true;
    } catch (error) {
      if (!context.mounted) return false;
      if (await EntitlementGate.present(context, error)) return false;
      Util.showError(messenger, l10n.failedToLoadEmberAccounts(error.toString()));
      return false;
    }
  }

  Future<bool> add(
    BuildContext context,
    String apiKey, {
    int syncType = EmberUserAccount.publicOnlySyncType,
  }) {
    return _run(
      context,
      context.l10n.failedToAddEmberAccount,
      () => _emberUserAccountService.add(apiKey, syncType: syncType),
    );
  }

  Future<bool> activate(BuildContext context, int accountId) {
    return _run(
      context,
      context.l10n.failedToActivateEmberAccount,
      () => _emberUserAccountService.activate(accountId),
    );
  }

  Future<bool> disable(BuildContext context, int accountId) {
    return _run(
      context,
      context.l10n.failedToDisableEmberAccount,
      () => _emberUserAccountService.disable(accountId),
    );
  }

  Future<bool> delete(BuildContext context, int accountId) {
    return _run(
      context,
      context.l10n.failedToDeleteEmberAccount,
      () => _emberUserAccountService.delete(accountId),
    );
  }

  Future<bool> test(BuildContext context, int accountId) {
    return _run(
      context,
      context.l10n.emberConnectionTestFailed,
      () => _emberUserAccountService.test(accountId),
    );
  }

  Future<bool> nextSyncType(BuildContext context, int accountId) {
    return _run(
      context,
      context.l10n.failedToChangeEmberSyncMode,
      () => _emberUserAccountService.nextSyncType(accountId),
    );
  }

  Future<bool> _run(
    BuildContext context,
    String message,
    Future<bool> Function() action,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      return await action();
    } catch (error) {
      if (!context.mounted) return false;
      if (await EntitlementGate.present(context, error)) return false;
      Util.showError(messenger, '$message: $error');
      return false;
    }
  }
}
