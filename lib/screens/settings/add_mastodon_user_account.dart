import 'package:flutter/material.dart';
import 'package:happy_notes/entities/mastodon_user_account.dart';

import '../../dependency_injection.dart';
import '../../l10n/localizations.dart';
import '../../services/entitlement_gate.dart';
import '../../services/mastodon_service.dart';
import '../../theme/happy_theme.dart';
import '../../utils/open_auth_url.dart';
import '../../utils/util.dart';
import '../../widgets/sync_setting_card.dart';

String normalizeMastodonInstanceUrl(String input) {
  var instanceUrl = input.toLowerCase().trim();
  if (!instanceUrl.startsWith('http://') && !instanceUrl.startsWith('https://')) {
    instanceUrl = 'https://$instanceUrl';
  }
  while (instanceUrl.endsWith('/')) {
    instanceUrl = instanceUrl.substring(0, instanceUrl.length - 1);
  }
  return instanceUrl;
}

class AddMastodonUserAccount extends StatefulWidget {
  final MastodonUserAccount? setting;
  final MastodonService? service;

  const AddMastodonUserAccount({super.key, this.setting, this.service});

  @override
  AddMastodonUserAccountState createState() => AddMastodonUserAccountState();
}

class AddMastodonUserAccountState extends State<AddMastodonUserAccount> {
  final _formKey = GlobalKey<FormState>();
  late final MastodonService _mastodonService;
  late final TextEditingController _instanceController;
  bool _authorizing = false;

  @override
  void initState() {
    super.initState();
    _mastodonService = widget.service ?? locator<MastodonService>();
    _instanceController = TextEditingController(
      text: widget.setting?.instanceUrl ?? 'https://mastodon.social',
    );
  }

  @override
  void dispose() {
    _instanceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.addMastodonAccount),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SyncSettingCard(
              child: TextFormField(
                controller: _instanceController,
                decoration: InputDecoration(
                  labelText: l10n.mastodonInstanceUrl,
                  hintText: 'https://mastodon.social',
                  border: const OutlineInputBorder(
                    borderRadius: HappyTheme.inputRadius,
                  ),
                ),
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return l10n.requiredField(l10n.mastodonInstanceUrl);
                  }
                  return null;
                },
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _authorizing ? null : () async => _initializeAuthorization(context),
              style: ElevatedButton.styleFrom(
                shape: const RoundedRectangleBorder(
                  borderRadius: HappyTheme.pillRadius,
                ),
              ),
              child: _authorizing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l10n.authorize),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _initializeAuthorization(BuildContext context) async {
    if (!_formKey.currentState!.validate()) return;

    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final navigator = Navigator.of(context);
    setState(() => _authorizing = true);
    try {
      final instanceUrl = normalizeMastodonInstanceUrl(
        _instanceController.text,
      );
      await _mastodonService.authorize(
        instanceUrl,
        (url) => openAuthUrl(context, url),
      );
      if (!context.mounted) return;
      Util.showInfo(scaffoldMessenger, l10n.authorizationSuccessful);
      navigator.pop();
    } catch (error) {
      if (!context.mounted) return;
      if (!await EntitlementGate.present(context, error)) {
        Util.showError(
          scaffoldMessenger,
          l10n.authorizationFailed(error.toString()),
        );
      }
    } finally {
      if (mounted) setState(() => _authorizing = false);
    }
  }
}
