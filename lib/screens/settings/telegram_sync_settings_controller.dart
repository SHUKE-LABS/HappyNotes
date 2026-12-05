import 'package:flutter/material.dart';
import 'package:happy_notes/entities/telegram_settings.dart';

import '../../services/telegram_settings_service.dart';
import '../../services/entitlement_gate.dart';
import '../../utils/util.dart';
import '../../l10n/localizations.dart';

class TelegramSyncSettingsController {
  final TelegramSettingsService _telegramSettingService;
  bool isLoading = false;
  List<TelegramSettings> telegramSettings = [];

  TelegramSyncSettingsController({required TelegramSettingsService telegramSettingService})
      : _telegramSettingService = telegramSettingService;

  Future<void> getTelegramSettings(BuildContext context) async {
    final scaffoldContext = ScaffoldMessenger.of(context);
    try {
      isLoading = true;
      telegramSettings = await _telegramSettingService.getAll();
    } catch (error) {
      if (!context.mounted) return;
      if (await EntitlementGate.present(context, error)) return;
      Util.showError(scaffoldContext, error.toString());
    } finally {
      isLoading = false;
    }
  }

  Future<bool> addTelegramSetting(TelegramSettings setting) async {
    return await _telegramSettingService.add(setting);
  }

  Future<bool> testTelegramSetting(BuildContext context, TelegramSettings setting) async {
    final scaffoldContext = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      return await _telegramSettingService.test(setting);
    } catch (error) {
      if (!context.mounted) return false;
      if (await EntitlementGate.present(context, error)) return false;
      Util.showError(scaffoldContext, l10n.testFailed(error.toString()));
      return false;
    }
  }

  Future<bool> activateTelegramSetting(TelegramSettings setting) async {
    return await _telegramSettingService.activate(setting);
  }

  Future<bool> disableTelegramSetting(TelegramSettings setting) async {
    return await _telegramSettingService.disable(setting);
  }

  Future<bool> deleteTelegramSetting(TelegramSettings setting) async {
    return await _telegramSettingService.delete(setting);
  }
}
