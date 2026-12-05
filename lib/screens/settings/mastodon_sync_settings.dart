import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:happy_notes/screens/settings/mastodon_sync_settings_controller.dart';
import '../../dependency_injection.dart';
import '../../services/dialog_services.dart';
import '../../services/entitlement_gate.dart';
import '../../utils/util.dart';
import 'add_mastodon_user_account.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';

class MastodonSyncSettings extends StatefulWidget {
  const MastodonSyncSettings({super.key});

  @override
  MastodonSyncSettingsState createState() => MastodonSyncSettingsState();
}

class MastodonSyncSettingsState extends State<MastodonSyncSettings> {
  final MastodonSyncSettingsController _settingsController =
      locator<MastodonSyncSettingsController>();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadSyncSettings();
  }

  Future<void> _loadSyncSettings() async {
    await _settingsController.getMastodonSettings(context);
    setState(() {
      // syncSettings = settings;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.mastodonSync),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => AddMastodonUserAccount(
                    setting: _settingsController.mastodonSettings.lastOrNull,
                  ),
                ),
              ).then((_) {
                _loadSyncSettings();
              });
            },
            icon: const Icon(Icons.add),
            label: Text(l10n.add),
          ),
        ],
      ),
      body: ListView.builder(
        itemCount: _settingsController.mastodonSettings.length,
        itemBuilder: (context, index) {
          final setting = _settingsController.mastodonSettings[index];
          final colors = happyColors(context);
          return Column(
            children: [
              Card(
                child: ListTile(
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText.rich(
                        TextSpan(
                          style: DefaultTextStyle.of(context).style,
                          children: [
                            TextSpan(
                              text: '${l10n.syncType}: ',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            TextSpan(
                              text: _syncTypeText(setting.syncType, l10n),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    color: colors.accent,
                                    fontSize: 16,
                                  ),
                              recognizer: TapGestureRecognizer()
                                ..onTap = () async {
                                  await _settingsController.nextSyncType(
                                      context, setting);
                                  _loadSyncSettings();
                                },
                            ),
                          ],
                        ),
                      ),
                      SelectableText.rich(
                        TextSpan(
                          style: DefaultTextStyle.of(context).style,
                          children: [
                            TextSpan(
                              text: '${l10n.instance}: ',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            TextSpan(text: setting.instanceUrl),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 8.0),
                        child: Text(
                          _statusText(setting.statusText, l10n),
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontSize: 16.0,
                                    fontWeight: FontWeight.bold,
                                    color: setting.isActive
                                        ? colors.ink
                                        : setting.isDisabled
                                            ? colors.warn
                                            : colors.danger,
                                  ),
                        ),
                      ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (setting.isActive || setting.isDisabled)
                        TextButton.icon(
                          onPressed: () async {
                            final scaffoldMessenger =
                                ScaffoldMessenger.of(context);
                            try {
                              if (setting.isDisabled) {
                                await _settingsController
                                    .activateMastodonSetting(setting);
                              }
                              if (setting.isActive) {
                                await _settingsController
                                    .disableMastodonSetting(setting);
                              }
                            } catch (e) {
                              if (!context.mounted) return;
                              if (!await EntitlementGate.present(context, e)) {
                                Util.showError(scaffoldMessenger, e.toString());
                              }
                            }
                            _loadSyncSettings();
                          },
                          icon: Icon(
                            setting.isActive ? Icons.pause : Icons.play_arrow,
                            color:
                                setting.isActive ? colors.warn : colors.accent,
                          ),
                          label: Text(
                              setting.isActive ? l10n.disable : l10n.activate),
                        ),
                      TextButton.icon(
                        onPressed: () async {
                          if (true ==
                              await DialogService.showConfirmDialog(context)) {
                            await _settingsController
                                .deleteMastodonSetting(setting);
                            _loadSyncSettings();
                          }
                        },
                        icon: Icon(Icons.delete, color: colors.danger),
                        label: Text(l10n.delete),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _syncTypeText(int syncType, AppLocalizations l10n) {
    return switch (syncType) {
      1 => l10n.allNotes,
      2 => l10n.publicNotesOnly,
      3 => l10n.notesWithServiceTag('Mastodon'),
      _ => l10n.unknown,
    };
  }

  String _statusText(String? status, AppLocalizations l10n) {
    return switch (status) {
      'Normal' => l10n.normal,
      'Disabled' => l10n.disabled,
      'Created' => l10n.normal,
      _ => status ?? l10n.unknown,
    };
  }
}
