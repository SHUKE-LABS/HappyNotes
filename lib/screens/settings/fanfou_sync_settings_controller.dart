import 'package:flutter/material.dart';
import 'package:happy_notes/entities/fanfou_user_account.dart';

import '../../services/fanfou_user_account_service.dart';
import '../../utils/util.dart';
import '../../l10n/localizations.dart';

class FanfouSyncSettingsController {
  final FanfouUserAccountService _fanfouSettingService;
  bool isLoading = false;
  List<FanfouUserAccount> fanfouSettings = [];

  FanfouSyncSettingsController({required FanfouUserAccountService fanfouUserAccountService})
      : _fanfouSettingService = fanfouUserAccountService;

  Future<void> getFanfouSettings(BuildContext context) async {
    final scaffoldContext = ScaffoldMessenger.of(context);
    try {
      isLoading = true;
      fanfouSettings = await _fanfouSettingService.getAll();
    } catch (error) {
      Util.showError(scaffoldContext, error.toString());
    } finally {
      isLoading = false;
    }
  }

  Future<void> setSyncType(BuildContext context, int syncType) async {
    final scaffoldContext = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      await _fanfouSettingService.setSyncType(syncType);
    } catch (error) {
      if (!context.mounted) return;
      Util.showError(scaffoldContext, l10n.failedToSaveSettings(error.toString()));
    }
  }

  Future<bool> activateFanfouSetting() async {
    return await _fanfouSettingService.activate();
  }

  Future<bool> disableFanfouSetting() async {
    return await _fanfouSettingService.disable();
  }

  Future<bool> deleteFanfouSetting() async {
    return await _fanfouSettingService.delete();
  }
}
