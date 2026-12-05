import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:happy_notes/screens/settings/fanfou_sync_settings_controller.dart';
import '../../dependency_injection.dart';
import '../../services/dialog_services.dart';
import '../../utils/util.dart';
import 'add_fanfou_user_account.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';

class FanfouSyncSettings extends StatefulWidget {
  const FanfouSyncSettings({super.key});

  @override
  FanfouSyncSettingsState createState() => FanfouSyncSettingsState();
}

class FanfouSyncSettingsState extends State<FanfouSyncSettings> {
  final FanfouSyncSettingsController _settingsController =
      locator<FanfouSyncSettingsController>();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadSyncSettings();
  }

  Future<void> _loadSyncSettings() async {
    await _settingsController.getFanfouSettings(context);
    if (!mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.fanfouSync),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const AddFanfouUserAccount(),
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
        itemCount: _settingsController.fanfouSettings.length,
        itemBuilder: (context, index) {
          final setting = _settingsController.fanfouSettings[index];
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
                                  await _settingsController
                                      .nextSyncType(context);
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
                              text: '${l10n.account}: ',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            TextSpan(text: setting.fanfouUserId ?? ''),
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
                                    .activateFanfouSetting();
                              }
                              if (setting.isActive) {
                                await _settingsController
                                    .disableFanfouSetting();
                              }
                            } catch (e) {
                              if (!mounted) return;
                              Util.showError(scaffoldMessenger, e.toString());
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
                          final scaffoldMessenger =
                              ScaffoldMessenger.of(context);
                          if (true ==
                              await DialogService.showConfirmDialog(context)) {
                            try {
                              await _settingsController.deleteFanfouSetting();
                            } catch (e) {
                              if (!mounted) return;
                              Util.showError(scaffoldMessenger, e.toString());
                            }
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
      3 => l10n.notesWithServiceTag('Fanfou'),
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
