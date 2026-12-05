import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../dependency_injection.dart';
import '../../entities/ember_user_account.dart';
import '../../utils/util.dart';
import 'ember_sync_settings_controller.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_theme.dart';
import '../../widgets/sync_setting_card.dart';

class AddEmberAccount extends StatefulWidget {
  const AddEmberAccount({super.key});

  @override
  State<AddEmberAccount> createState() => AddEmberAccountState();
}

class AddEmberAccountState extends State<AddEmberAccount> {
  final _formKey = GlobalKey<FormState>();
  final _apiKeyController = TextEditingController();
  final EmberSyncSettingsController _settingsController = locator<EmberSyncSettingsController>();
  int _syncType = EmberUserAccount.publicOnlySyncType;
  bool _isSaving = false;

  @override
  void dispose() {
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final saved = await _settingsController.add(
      context,
      _apiKeyController.text.trim(),
      syncType: _syncType,
    );

    if (!mounted) return;
    setState(() => _isSaving = false);
    if (saved) {
      Util.showInfo(messenger, context.l10n.emberAccountAdded);
      navigator.pop();
    }
  }

  Future<void> _openApiKeyPage() async {
    await launchUrl(
      Uri.parse('https://ember.shukelabs.com/settings'),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.addEmberAccount)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SyncSettingCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: _apiKeyController,
                    decoration: InputDecoration(
                      labelText: l10n.emberApiKey,
                      border: const OutlineInputBorder(
                        borderRadius: HappyTheme.inputRadius,
                      ),
                    ),
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return l10n.emberApiKeyRequired;
                      }
                      return null;
                    },
                    textInputAction: TextInputAction.next,
                    onFieldSubmitted: (_) {
                      if (!_isSaving) _save();
                    },
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _openApiKeyPage,
                      child: Text(l10n.addAccount),
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    decoration: InputDecoration(
                      labelText: l10n.syncMode,
                      border: const OutlineInputBorder(
                        borderRadius: HappyTheme.inputRadius,
                      ),
                    ),
                    initialValue: _syncType,
                    items: [
                      DropdownMenuItem<int>(
                        value: EmberUserAccount.publicOnlySyncType,
                        child: Text(l10n.allPublicNotes),
                      ),
                      DropdownMenuItem<int>(
                        value: EmberUserAccount.tagEmberOnlySyncType,
                        child: Text(l10n.emberTaggedNotes),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _syncType = value);
                    },
                    validator: (value) => value == null ? l10n.syncModeRequired : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                shape: const RoundedRectangleBorder(
                  borderRadius: HappyTheme.pillRadius,
                ),
              ),
              onPressed: _isSaving ? null : _save,
              child: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l10n.save),
            ),
          ],
        ),
      ),
    );
  }
}
