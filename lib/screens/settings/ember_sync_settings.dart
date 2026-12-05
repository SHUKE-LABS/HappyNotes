import 'package:flutter/material.dart';

import '../../dependency_injection.dart';
import '../../entities/ember_user_account.dart';
import '../../l10n/localizations.dart';
import '../../services/dialog_services.dart';
import '../../theme/happy_colors.dart';
import '../../utils/util.dart';
import '../../widgets/state_message.dart';
import '../../widgets/sync_setting_card.dart';
import 'add_ember_account.dart';
import 'ember_sync_settings_controller.dart';

class EmberSyncSettings extends StatefulWidget {
  const EmberSyncSettings({super.key});

  @override
  State<EmberSyncSettings> createState() => EmberSyncSettingsState();
}

class EmberSyncSettingsState extends State<EmberSyncSettings> {
  final EmberSyncSettingsController _settingsController = locator<EmberSyncSettingsController>();
  bool _isLoading = true;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _loadAccounts();
    }
  }

  Future<void> _loadAccounts() async {
    if (mounted) setState(() => _isLoading = true);
    await _settingsController.load(context);
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _runAction(
    Future<bool> Function() action, {
    String? successMessage,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    if (await action()) {
      if (successMessage != null) Util.showInfo(messenger, successMessage);
      if (mounted) await _loadAccounts();
    }
  }

  Widget _buildAccountCard(EmberUserAccount account) {
    final iconOnly = MediaQuery.of(context).size.width < 600;
    final l10n = context.l10n;
    final colors = happyColors(context);

    return SyncSettingCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(
            account.emberUrl,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          SyncStatusPill(
            label: _statusText(account.status, l10n),
            variant: _statusVariant(account),
          ),
          if (account.lastError?.isNotEmpty == true) ...[
            const SizedBox(height: 8),
            SelectableText(
              account.lastError!,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colors.danger),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                '${l10n.syncMode}: ',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              Flexible(
                child: TextButton(
                  onPressed: () => _runAction(
                    () => _settingsController.nextSyncType(context, account.id),
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(_syncTypeText(account.syncType, l10n)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                if (account.isActive || account.isDisabled)
                  SyncActionButton(
                    icon: account.isActive ? Icons.pause : Icons.play_arrow,
                    label: account.isActive ? l10n.disable : l10n.activate,
                    iconOnly: iconOnly,
                    color: account.isActive ? colors.warn : colors.accent,
                    onPressed: () => _runAction(
                      () => account.isActive
                          ? _settingsController.disable(context, account.id)
                          : _settingsController.activate(context, account.id),
                    ),
                  ),
                SyncActionButton(
                  icon: Icons.send,
                  label: l10n.test,
                  iconOnly: iconOnly,
                  color: colors.accent,
                  onPressed: () => _runAction(
                    () => _settingsController.test(context, account.id),
                    successMessage: l10n.emberTestSucceeded,
                  ),
                ),
                SyncActionButton(
                  icon: Icons.delete,
                  label: l10n.delete,
                  iconOnly: iconOnly,
                  color: colors.danger,
                  onPressed: () async {
                    if (await DialogService.showConfirmDialog(context) == true && mounted) {
                      await _runAction(
                        () => _settingsController.delete(context, account.id),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return StateMessage(
      title: context.l10n.noEmberAccounts,
      subtitle: context.l10n.tapAddToConfigure,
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
          MaterialPageRoute(builder: (_) => const AddEmberAccount()),
        ).then((_) => _loadAccounts());
      },
      icon: const Icon(Icons.add),
      label: Text(iconOnly ? '' : l10n.add),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.emberSync),
        actions: [
          iconOnly ? Tooltip(message: l10n.add, child: addButton) : addButton,
        ],
      ),
      body: SyncSettingsListView(
        isLoading: _isLoading,
        isEmpty: _settingsController.emberAccounts.isEmpty,
        emptyState: _buildEmptyState(),
        itemCount: _settingsController.emberAccounts.length,
        itemBuilder: (_, index) => _buildAccountCard(_settingsController.emberAccounts[index]),
        onRefresh: _loadAccounts,
      ),
    );
  }

  String _syncTypeText(int syncType, AppLocalizations l10n) {
    return switch (syncType) {
      EmberUserAccount.publicOnlySyncType => l10n.allPublicNotes,
      EmberUserAccount.tagEmberOnlySyncType => l10n.emberTaggedNotes,
      _ => l10n.unknown,
    };
  }

  SyncStatusPillVariant _statusVariant(EmberUserAccount account) {
    if (account.isActive) return SyncStatusPillVariant.success;
    if (account.isDisabled) return SyncStatusPillVariant.warning;
    if (account.isUntested) return SyncStatusPillVariant.warning;
    return SyncStatusPillVariant.danger;
  }

  String _statusText(String status, AppLocalizations l10n) {
    return switch (status) {
      'Normal' => l10n.normal,
      'Disabled' => l10n.disabled,
      'Untested' => l10n.untested,
      _ => status.isEmpty ? l10n.unknown : status,
    };
  }
}
