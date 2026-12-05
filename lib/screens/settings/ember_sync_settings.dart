import 'package:flutter/material.dart';

import '../../dependency_injection.dart';
import '../../entities/ember_user_account.dart';
import '../../services/dialog_services.dart';
import '../../utils/util.dart';
import 'add_ember_account.dart';
import 'ember_sync_settings_controller.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';

class EmberSyncSettings extends StatefulWidget {
  const EmberSyncSettings({super.key});

  @override
  State<EmberSyncSettings> createState() => EmberSyncSettingsState();
}

class EmberSyncSettingsState extends State<EmberSyncSettings> {
  final EmberSyncSettingsController _settingsController =
      locator<EmberSyncSettingsController>();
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
      await _loadAccounts();
    }
  }

  Color _statusColor(EmberUserAccount account) {
    final colors = happyColors(context);
    if (account.isActive) return colors.ink;
    if (account.isDisabled) return colors.warn;
    return colors.danger;
  }

  Widget _buildAccountCard(EmberUserAccount account) {
    final iconOnly = MediaQuery.of(context).size.width < 600;
    final colors = happyColors(context);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              account.emberUrl,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: account.isActive
                    ? colors.successBackground
                    : account.isDisabled
                        ? colors.warnBackground
                        : colors.danger.withValues(alpha: 0.12),
                borderRadius: HappyTheme.pillRadius,
              ),
              child: Text(
                _statusText(account.status, context.l10n),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: _statusColor(account),
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ),
            if (account.lastError?.isNotEmpty == true) ...[
              const SizedBox(height: 8),
              Text(
                account.lastError!,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: colors.danger),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  '${context.l10n.syncMode}: ',
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                TextButton(
                  onPressed: () => _runAction(
                    () => _settingsController.nextSyncType(context, account.id),
                  ),
                  child: Text(_syncTypeText(account.syncType, context.l10n)),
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
                    _actionButton(
                      icon: account.isActive ? Icons.pause : Icons.play_arrow,
                      label: account.isActive
                          ? context.l10n.disable
                          : context.l10n.activate,
                      iconOnly: iconOnly,
                      color: account.isActive ? colors.warn : colors.accent,
                      onPressed: () => _runAction(
                        () => account.isActive
                            ? _settingsController.disable(context, account.id)
                            : _settingsController.activate(context, account.id),
                      ),
                    ),
                  _actionButton(
                    icon: Icons.send,
                    label: context.l10n.test,
                    iconOnly: iconOnly,
                    color: colors.accent,
                    onPressed: () => _runAction(
                      () => _settingsController.test(context, account.id),
                      successMessage: context.l10n.emberTestSucceeded,
                    ),
                  ),
                  _actionButton(
                    icon: Icons.delete,
                    label: context.l10n.delete,
                    iconOnly: iconOnly,
                    color: colors.danger,
                    onPressed: () async {
                      if (await DialogService.showConfirmDialog(context) ==
                              true &&
                          mounted) {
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
      ),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required bool iconOnly,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, color: color),
      label: Text(iconOnly ? '' : label),
      style: TextButton.styleFrom(
        padding: EdgeInsets.symmetric(horizontal: iconOnly ? 8 : 12),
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

  String _statusText(String status, AppLocalizations l10n) {
    return switch (status) {
      'Normal' => l10n.normal,
      'Disabled' => l10n.disabled,
      'Untested' => l10n.untested,
      _ => status.isEmpty ? l10n.unknown : status,
    };
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.sync_disabled,
              size: 64, color: happyColors(context).muted),
          SizedBox(height: 16),
          Text(
            context.l10n.noEmberAccounts,
            style:
                Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 18),
          ),
          SizedBox(height: 8),
          Text(context.l10n.tapAddToConfigure),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.emberSync),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AddEmberAccount()),
              ).then((_) => _loadAccounts());
            },
            icon: const Icon(Icons.add),
            label: Text(context.l10n.add),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadAccounts,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _settingsController.emberAccounts.isEmpty
                ? _buildEmptyState()
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: _settingsController.emberAccounts.length,
                    itemBuilder: (_, index) => _buildAccountCard(
                        _settingsController.emberAccounts[index]),
                  ),
      ),
    );
  }
}
