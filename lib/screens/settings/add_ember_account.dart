import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../dependency_injection.dart';
import '../../entities/ember_user_account.dart';
import '../../utils/util.dart';
import 'ember_sync_settings_controller.dart';

class AddEmberAccount extends StatefulWidget {
  const AddEmberAccount({super.key});

  @override
  State<AddEmberAccount> createState() => AddEmberAccountState();
}

class AddEmberAccountState extends State<AddEmberAccount> {
  final _formKey = GlobalKey<FormState>();
  final _apiKeyController = TextEditingController();
  final EmberSyncSettingsController _settingsController =
      locator<EmberSyncSettingsController>();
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
      Util.showInfo(messenger, 'Ember account added.');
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
    return Scaffold(
      appBar: AppBar(title: const Text('Add Ember Account')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _apiKeyController,
              decoration: const InputDecoration(
                labelText: 'Ember API Key',
                border: OutlineInputBorder(),
              ),
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Ember API Key is required';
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
                child: const Text('Get an API key'),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              decoration: const InputDecoration(
                labelText: 'Sync mode',
                border: OutlineInputBorder(),
              ),
              initialValue: _syncType,
              items: const [
                DropdownMenuItem<int>(
                  value: EmberUserAccount.publicOnlySyncType,
                  child: Text(EmberUserAccount.publicOnlySyncTypeLabel),
                ),
                DropdownMenuItem<int>(
                  value: EmberUserAccount.tagEmberOnlySyncType,
                  child: Text(EmberUserAccount.tagEmberOnlySyncTypeLabel),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _syncType = value);
              },
              validator: (value) =>
                  value == null ? 'Sync mode is required' : null,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _isSaving ? null : _save,
              child: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
