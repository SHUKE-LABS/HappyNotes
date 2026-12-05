import 'package:flutter/material.dart';

import '../../dependency_injection.dart';
import '../../l10n/localizations.dart';
import '../../services/fanfou_service.dart';
import '../../theme/happy_theme.dart';
import '../../utils/open_auth_url.dart';
import '../../utils/util.dart';
import '../../widgets/sync_setting_card.dart';

class AddFanfouUserAccount extends StatefulWidget {
  final FanfouService? service;

  const AddFanfouUserAccount({super.key, this.service});

  @override
  AddFanfouUserAccountState createState() => AddFanfouUserAccountState();
}

class AddFanfouUserAccountState extends State<AddFanfouUserAccount> {
  late final FanfouService _fanfouService;
  bool _authorizing = false;

  @override
  void initState() {
    super.initState();
    _fanfouService = widget.service ?? locator<FanfouService>();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.addFanfouAccount),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SyncSettingCard(
            child: Text(l10n.authorizeFanfouDescription),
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
    );
  }

  Future<void> _initializeAuthorization(BuildContext context) async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final navigator = Navigator.of(context);
    setState(() => _authorizing = true);
    try {
      await _fanfouService.authorize((url) => openAuthUrl(context, url));
      if (!context.mounted) return;
      Util.showInfo(scaffoldMessenger, l10n.authorizationSuccessful);
      navigator.pop();
    } catch (error) {
      if (context.mounted) {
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
