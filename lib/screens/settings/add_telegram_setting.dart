import 'package:flutter/material.dart';
import 'package:happy_notes/entities/telegram_settings.dart';
import '../../dependency_injection.dart';
import '../../services/dialog_services.dart';
import 'telegram_sync_settings_controller.dart';
import '../../utils/util.dart'; // Import Util
import '../../services/entitlement_gate.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';

class AddTelegramSetting extends StatefulWidget {
  final TelegramSettings? setting;
  const AddTelegramSetting({super.key, this.setting});

  @override
  AddTelegramSettingState createState() => AddTelegramSettingState();
}

class AddTelegramSettingState extends State<AddTelegramSetting> {
  final TextEditingController _channelIdController = TextEditingController();
  final TextEditingController _channelNameController = TextEditingController();
  final TextEditingController _tokenController = TextEditingController();
  final TextEditingController _remarkController = TextEditingController();
  final TextEditingController _tagController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  int _syncType = 3;
  bool _isLoading = false;
  final TelegramSyncSettingsController _settingsController =
      locator<TelegramSyncSettingsController>();

  @override
  void initState() {
    super.initState();
    if (widget.setting != null) {
      _tokenController.text = 'the same token as the last setting';
      _remarkController.text = widget.setting!.tokenRemark!;
    }
  }

  @override
  void dispose() {
    _channelIdController.dispose();
    _channelNameController.dispose();
    _tokenController.dispose();
    _remarkController.dispose();
    _tagController.dispose();
    super.dispose();
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    String? hint,
    String? Function(String?)? validator,
    bool obscureText = false,
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        obscureText: obscureText,
        maxLines: maxLines,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          errorMaxLines: 2,
        ),
        validator: validator ??
            (value) {
              if (value == null || value.trim().isEmpty) {
                return this.context.l10n.requiredField(label);
              }
              return null;
            },
      ),
    );
  }

  Future<void> _saveSetting() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final setting = TelegramSettings(
        syncType: _syncType,
        syncValue: _syncType == 4 ? _tagController.text : '',
        channelId: _channelIdController.text.trim(),
        channelName: _channelNameController.text.trim(),
        tokenRemark: _remarkController.text.trim(),
        encryptedToken: _tokenController.text.trim(),
      );
      await _settingsController.addTelegramSetting(setting);
      if (mounted) {
        // The setting is saved but untested and may not sync. Remind the user
        // to test it, without blocking — either choice keeps the setting saved.
        final testNow = await DialogService.showConfirmDialog(
          context,
          title: context.l10n.testSettingQuestion,
          text: context.l10n.testSettingDescription,
          noText: context.l10n.later,
          yesText: context.l10n.testNow,
        );
        if (testNow == true && mounted) {
          final messenger = ScaffoldMessenger.of(context);
          if (await _settingsController.testTelegramSetting(context, setting)) {
            Util.showInfo(messenger, context.l10n.testMessageSentSuccessfully);
          }
        }
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        if (!context.mounted) return;
        if (!await EntitlementGate.present(context, e)) {
          Util.showError(
              messenger, context.l10n.failedToSaveSettings(e.toString()));
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = happyColors(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.addTelegramAccount),
        actions: [
          if (_isLoading)
            Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.0),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(colors.surface),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.syncSettings,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontSize: 18),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<int>(
                        decoration: InputDecoration(
                          labelText: l10n.sourceNote,
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                        ),
                        initialValue: _syncType,
                        items: [
                          DropdownMenuItem<int>(
                            value: 1,
                            child: Text(l10n.publicNotes),
                          ),
                          DropdownMenuItem<int>(
                            value: 2,
                            child: Text(l10n.privateNotes),
                          ),
                          DropdownMenuItem<int>(
                            value: 3,
                            child: Text(l10n.allNotes),
                          ),
                          DropdownMenuItem<int>(
                            value: 4,
                            child: Text(l10n.notesWithSpecificTag),
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => _syncType = value!),
                        validator: (value) {
                          if (value == null) {
                            return l10n.selectSourceNoteType;
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      if (_syncType == 4)
                        _buildInputField(
                          controller: _tagController,
                          label: l10n.tag,
                          hint: l10n.tagHint,
                          validator: (value) {
                            if (_syncType == 4 &&
                                (value == null || value.trim().isEmpty)) {
                              return l10n.tagRequiredForSync;
                            }
                            return null;
                          },
                        ),
                      _buildInputField(
                        controller: _channelIdController,
                        label: l10n.channelId,
                        hint: l10n.telegramChannelIdHint,
                        keyboardType: TextInputType.text,
                      ),
                      _buildInputField(
                        controller: _channelNameController,
                        label: l10n.channelName,
                        hint: l10n.channelNameHint,
                        keyboardType: TextInputType.text,
                      ),
                      _buildInputField(
                        controller: _tokenController,
                        label: l10n.botToken,
                        hint: l10n.botTokenHint,
                        obscureText: false,
                      ),
                      _buildInputField(
                        controller: _remarkController,
                        label: l10n.tokenRemark,
                        hint: l10n.tokenRemarkHint,
                        maxLines: 2,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: colors.accent,
                    foregroundColor: colors.surface,
                  ),
                  onPressed: _isLoading ? null : _saveSetting,
                  child: _isLoading
                      ? SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(colors.surface),
                          ),
                        )
                      : Text(
                          l10n.saveSettings,
                          style: Theme.of(context)
                              .textTheme
                              .labelLarge
                              ?.copyWith(fontSize: 16),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
