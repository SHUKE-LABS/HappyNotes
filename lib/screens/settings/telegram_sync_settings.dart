import 'package:flutter/material.dart';
import 'package:happy_notes/screens/settings/telegram_sync_settings_controller.dart';
import '../../dependency_injection.dart';
import '../../entities/telegram_settings.dart';
import '../../services/dialog_services.dart';
import '../../services/entitlement_gate.dart';
import '../../utils/util.dart';
import 'add_telegram_setting.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';

class TelegramSyncSettings extends StatefulWidget {
  const TelegramSyncSettings({super.key});

  @override
  TelegramSyncSettingsState createState() => TelegramSyncSettingsState();
}

class TelegramSyncSettingsState extends State<TelegramSyncSettings> {
  final TelegramSyncSettingsController _settingsController =
      locator<TelegramSyncSettingsController>();
  bool _isLoading = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadSyncSettings();
  }

  Future<void> _loadSyncSettings() async {
    setState(() => _isLoading = true);
    try {
      await _settingsController.getTelegramSettings(context);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Widget _buildInfoRow(String label, String value) {
    final colors = happyColors(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colors.ink,
                ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: colors.ink),
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    Color? iconColor,
    bool compact = false,
  }) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, color: iconColor, size: 20),
      label: Text(compact ? '' : label),
      style: TextButton.styleFrom(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 12,
          vertical: 8,
        ),
      ),
    );
  }

  Widget _buildSettingCard(TelegramSettings setting) {
    final isSmallScreen = MediaQuery.of(context).size.width < 600;
    final l10n = context.l10n;
    final colors = happyColors(context);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildInfoRow(
                  l10n.noteType,
                  '${_getSyncTypeDescription(setting.syncType)}'
                  '${setting.syncType == 4 ? ' - ${setting.syncValue}' : ''}',
                ),
                const SizedBox(height: 8),
                _buildInfoRow(l10n.channel,
                    '${setting.channelName}/${setting.channelId}'),
                const SizedBox(height: 8),
                _buildInfoRow(l10n.tokenRemark, setting.tokenRemark ?? ''),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: setting.isActive
                        ? colors.successBackground
                        : setting.isDisabled
                            ? colors.warnBackground
                            : colors.danger.withValues(alpha: 0.12),
                    borderRadius: HappyTheme.pillRadius,
                  ),
                  child: Text(
                    _statusText(setting.statusText, l10n),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: setting.isActive
                              ? colors.ink
                              : setting.isDisabled
                                  ? colors.warn
                                  : colors.danger,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                if (!setting.isTested) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: colors.warnBackground,
                      borderRadius: HappyTheme.pillRadius,
                    ),
                    child: Text(
                      l10n.untested,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: colors.warn,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                ],
                const Spacer(),
                Wrap(
                  spacing: 8,
                  children: [
                    if (setting.isActive || setting.isDisabled)
                      _buildActionButton(
                        icon: setting.isActive ? Icons.pause : Icons.play_arrow,
                        label: setting.isActive ? l10n.disable : l10n.activate,
                        iconColor:
                            setting.isActive ? colors.warn : colors.accent,
                        compact: isSmallScreen,
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            if (setting.isDisabled) {
                              await _settingsController
                                  .activateTelegramSetting(setting);
                            }
                            if (setting.isActive) {
                              await _settingsController
                                  .disableTelegramSetting(setting);
                            }
                          } catch (error) {
                            if (!mounted) return;
                            if (!await EntitlementGate.present(
                                context, error)) {
                              Util.showError(messenger, error.toString());
                            }
                          }
                          _loadSyncSettings();
                        },
                      ),
                    if (!setting.isTested)
                      _buildActionButton(
                        icon: Icons.send,
                        label: l10n.test,
                        iconColor: colors.accent,
                        compact: isSmallScreen,
                        onPressed: () async {
                          if (await _settingsController.testTelegramSetting(
                              context, setting)) {
                            _loadSyncSettings();
                          }
                        },
                      ),
                    _buildActionButton(
                      icon: Icons.delete,
                      label: l10n.delete,
                      iconColor: colors.danger,
                      compact: isSmallScreen,
                      onPressed: () async {
                        if (true ==
                            await DialogService.showConfirmDialog(context)) {
                          await _settingsController
                              .deleteTelegramSetting(setting);
                          _loadSyncSettings();
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.sync_disabled,
            size: 64,
            color: happyColors(context).muted,
          ),
          const SizedBox(height: 16),
          Text(
            context.l10n.noTelegramSyncSettings,
            style:
                Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 18),
          ),
          const SizedBox(height: 8),
          Text(
            context.l10n.addSyncSettingPrompt,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.telegramSync),
        actions: [
          TextButton.icon(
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
            label: Text(context.l10n.add),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadSyncSettings,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : SelectionArea(
                child: _settingsController.telegramSettings.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: _settingsController.telegramSettings.length,
                        itemBuilder: (context, index) {
                          return _buildSettingCard(
                              _settingsController.telegramSettings[index]);
                        },
                      ),
              ),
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

  String _statusText(String? status, AppLocalizations l10n) {
    return switch (status) {
      'Normal' => l10n.normal,
      'Disabled' => l10n.disabled,
      'Untested' => l10n.untested,
      _ => status ?? l10n.unknown,
    };
  }
}
