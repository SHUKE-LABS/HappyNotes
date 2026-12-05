import 'package:flutter/material.dart';
import 'package:happy_notes/screens/settings/telegram_sync_settings_controller.dart';

import '../../dependency_injection.dart';
import '../../entities/telegram_settings.dart';
import '../../l10n/localizations.dart';
import '../../services/dialog_services.dart';
import '../../services/entitlement_gate.dart';
import '../../theme/happy_colors.dart';
import '../../utils/util.dart';
import '../../widgets/state_message.dart';
import '../../widgets/sync_setting_card.dart';
import 'add_telegram_setting.dart';

class TelegramSyncSettings extends StatefulWidget {
  const TelegramSyncSettings({super.key});

  @override
  TelegramSyncSettingsState createState() => TelegramSyncSettingsState();
}

class TelegramSyncSettingsState extends State<TelegramSyncSettings> {
  final TelegramSyncSettingsController _settingsController = locator<TelegramSyncSettingsController>();
  bool _isLoading = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadSyncSettings();
  }

  Future<void> _loadSyncSettings() async {
    if (mounted) setState(() => _isLoading = true);
    try {
      await _settingsController.getTelegramSettings(context);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _buildSettingCard(TelegramSettings setting) {
    final iconOnly = MediaQuery.of(context).size.width < 600;
    final l10n = context.l10n;
    final colors = happyColors(context);

    return SyncSettingCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SyncInfoRow(
            label: l10n.noteType,
            value: '${_getSyncTypeDescription(setting.syncType)}'
                '${setting.syncType == 4 ? ' - ${setting.syncValue}' : ''}',
          ),
          const SizedBox(height: 8),
          SyncInfoRow(
            label: l10n.channel,
            value: '${setting.channelName}/${setting.channelId}',
          ),
          const SizedBox(height: 8),
          SyncInfoRow(
            label: l10n.tokenRemark,
            value: setting.tokenRemark ?? '',
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              SyncStatusPill(
                label: _statusText(setting.statusText, l10n),
                variant: _statusVariant(setting),
              ),
              if (!setting.isTested) ...[
                const SizedBox(width: 8),
                SyncStatusPill(
                  label: l10n.untested,
                  variant: SyncStatusPillVariant.warning,
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                if (setting.isActive || setting.isDisabled)
                  SyncActionButton(
                    icon: setting.isActive ? Icons.pause : Icons.play_arrow,
                    label: setting.isActive ? l10n.disable : l10n.activate,
                    color: setting.isActive ? colors.warn : colors.accent,
                    iconOnly: iconOnly,
                    onPressed: () => _toggleSetting(setting),
                  ),
                if (!setting.isTested)
                  SyncActionButton(
                    icon: Icons.send,
                    label: l10n.test,
                    color: colors.accent,
                    iconOnly: iconOnly,
                    onPressed: () => _testSetting(setting),
                  ),
                SyncActionButton(
                  icon: Icons.delete,
                  label: l10n.delete,
                  color: colors.danger,
                  iconOnly: iconOnly,
                  onPressed: () => _deleteSetting(setting),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleSetting(TelegramSettings setting) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (setting.isActive) {
        await _settingsController.disableTelegramSetting(setting);
      } else {
        await _settingsController.activateTelegramSetting(setting);
      }
    } catch (error) {
      if (!mounted) return;
      if (!await EntitlementGate.present(context, error)) {
        Util.showError(messenger, error.toString());
      }
    }
    if (mounted) await _loadSyncSettings();
  }

  Future<void> _testSetting(TelegramSettings setting) async {
    if (await _settingsController.testTelegramSetting(context, setting) && mounted) {
      await _loadSyncSettings();
    }
  }

  Future<void> _deleteSetting(TelegramSettings setting) async {
    if (await DialogService.showConfirmDialog(context) != true || !mounted) {
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    try {
      await _settingsController.deleteTelegramSetting(setting);
    } catch (error) {
      if (!mounted) return;
      if (!await EntitlementGate.present(context, error)) {
        Util.showError(messenger, error.toString());
      }
    }
    if (mounted) await _loadSyncSettings();
  }

  Widget _buildEmptyState() {
    return StateMessage(
      title: context.l10n.noTelegramSyncSettings,
      subtitle: context.l10n.addSyncSettingPrompt,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final iconOnly = MediaQuery.of(context).size.width < 600;
    final addButton = TextButton.icon(
      onPressed: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => AddTelegramSetting(
              setting: _settingsController.telegramSettings.lastOrNull,
            ),
          ),
        ).then((_) => _loadSyncSettings());
      },
      icon: const Icon(Icons.add),
      label: Text(iconOnly ? '' : l10n.add),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.telegramSync),
        actions: [
          iconOnly ? Tooltip(message: l10n.add, child: addButton) : addButton,
        ],
      ),
      body: SyncSettingsListView(
        isLoading: _isLoading,
        isEmpty: _settingsController.telegramSettings.isEmpty,
        emptyState: _buildEmptyState(),
        itemCount: _settingsController.telegramSettings.length,
        itemBuilder: (_, index) => _buildSettingCard(_settingsController.telegramSettings[index]),
        onRefresh: _loadSyncSettings,
      ),
    );
  }

  String _getSyncTypeDescription(int syncType) {
    final l10n = context.l10n;
    switch (syncType) {
      case 1:
        return l10n.public;
      case 2:
        return l10n.private;
      case 3:
        return l10n.allNotes;
      case 4:
        return l10n.tag;
      default:
        return l10n.unknown;
    }
  }

  SyncStatusPillVariant _statusVariant(TelegramSettings setting) {
    if (setting.isActive) return SyncStatusPillVariant.success;
    if (setting.isDisabled) return SyncStatusPillVariant.warning;
    return SyncStatusPillVariant.danger;
  }

  String _statusText(String? status, AppLocalizations l10n) {
    return switch (status) {
      'Normal' => l10n.normal,
      'Disabled' => l10n.disabled,
      'Untested' => l10n.untested,
      _ => status?.isNotEmpty == true ? status! : l10n.unknown,
    };
  }
}
