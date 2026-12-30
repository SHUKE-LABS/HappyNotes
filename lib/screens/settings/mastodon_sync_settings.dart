import 'package:flutter/material.dart';
import 'package:happy_notes/screens/settings/mastodon_sync_settings_controller.dart';

import '../../dependency_injection.dart';
import '../../entities/mastodon_user_account.dart';
import '../../l10n/localizations.dart';
import '../../services/dialog_services.dart';
import '../../services/entitlement_gate.dart';
import '../../theme/happy_colors.dart';
import '../../utils/util.dart';
import '../../widgets/state_message.dart';
import '../../widgets/sync_setting_card.dart';
import 'add_mastodon_user_account.dart';

class MastodonSyncSettings extends StatefulWidget {
  const MastodonSyncSettings({super.key});

  @override
  MastodonSyncSettingsState createState() => MastodonSyncSettingsState();
}

class MastodonSyncSettingsState extends State<MastodonSyncSettings> {
  final MastodonSyncSettingsController _settingsController = locator<MastodonSyncSettingsController>();
  bool _isLoading = true;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _loadSyncSettings();
    }
  }

  Future<void> _loadSyncSettings() async {
    if (mounted) setState(() => _isLoading = true);
    await _settingsController.getMastodonSettings(context);
    if (mounted) setState(() => _isLoading = false);
  }

  Widget _buildAccountCard(MastodonUserAccount setting) {
    final iconOnly = MediaQuery.of(context).size.width < 600;
    final l10n = context.l10n;
    final colors = happyColors(context);

    return SyncSettingCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSyncTypeRow(setting),
          const SizedBox(height: 8),
          SyncInfoRow(
            label: l10n.instance,
            value: setting.instanceUrl ?? '',
          ),
          const SizedBox(height: 12),
          SyncStatusPill(
            label: _statusText(setting.statusText, l10n),
            variant: _statusVariant(setting),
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

  Widget _buildSyncTypeRow(MastodonUserAccount setting) {
    final l10n = context.l10n;
    final labelStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 100, child: Text(l10n.syncType, style: labelStyle)),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () async {
                await _settingsController.nextSyncType(context, setting);
                if (mounted) await _loadSyncSettings();
              },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(_syncTypeText(setting.syncType, l10n)),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _toggleSetting(MastodonUserAccount setting) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (setting.isActive) {
        await _settingsController.disableMastodonSetting(setting);
      } else {
        await _settingsController.activateMastodonSetting(setting);
      }
    } catch (error) {
      if (!mounted) return;
      if (!await EntitlementGate.present(context, error)) {
        Util.showError(messenger, error.toString());
      }
    }
    if (mounted) await _loadSyncSettings();
  }

  Future<void> _deleteSetting(MastodonUserAccount setting) async {
    if (await DialogService.showConfirmDialog(context) != true || !mounted) {
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    try {
      await _settingsController.deleteMastodonSetting(setting);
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
      title: context.l10n.mastodonSync,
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
            builder: (context) => AddMastodonUserAccount(
              setting: _settingsController.mastodonSettings.lastOrNull,
            ),
          ),
        ).then((_) => _loadSyncSettings());
      },
      icon: const Icon(Icons.add),
      label: Text(iconOnly ? '' : l10n.add),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.mastodonSync),
        actions: [
          iconOnly ? Tooltip(message: l10n.add, child: addButton) : addButton,
        ],
      ),
      body: SyncSettingsListView(
        isLoading: _isLoading,
        isEmpty: _settingsController.mastodonSettings.isEmpty,
        emptyState: _buildEmptyState(),
        itemCount: _settingsController.mastodonSettings.length,
        itemBuilder: (_, index) => _buildAccountCard(_settingsController.mastodonSettings[index]),
        onRefresh: _loadSyncSettings,
      ),
    );
  }

  String _syncTypeText(int syncType, AppLocalizations l10n) {
    return switch (syncType) {
      // Older servers can still return 1; private notes are never synced to Mastodon.
      1 || 2 => l10n.publicNotesOnly,
      3 => l10n.notesWithServiceTag('Mastodon'),
      _ => l10n.unknown,
    };
  }

  SyncStatusPillVariant _statusVariant(MastodonUserAccount setting) {
    if (setting.isActive) return SyncStatusPillVariant.success;
    if (setting.isDisabled) return SyncStatusPillVariant.warning;
    if (setting.statusText == 'Untested') {
      return SyncStatusPillVariant.warning;
    }
    if (setting.statusText == 'Created') {
      return SyncStatusPillVariant.success;
    }
    return SyncStatusPillVariant.danger;
  }

  String _statusText(String? status, AppLocalizations l10n) {
    return switch (status) {
      'Normal' => l10n.normal,
      'Disabled' => l10n.disabled,
      'Created' => l10n.normal,
      _ => status?.isNotEmpty == true ? status! : l10n.unknown,
    };
  }
}
