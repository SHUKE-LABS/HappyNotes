import 'package:flutter/material.dart';
import '../../dependency_injection.dart';
import '../../services/fanfou_service.dart';
import '../../utils/open_auth_url.dart';
import '../../utils/util.dart';
import '../../l10n/localizations.dart';

class AddFanfouUserAccount extends StatefulWidget {
  const AddFanfouUserAccount({super.key});

  @override
  AddFanfouUserAccountState createState() => AddFanfouUserAccountState();
}

class AddFanfouUserAccountState extends State<AddFanfouUserAccount> {
  final _fanfouService = locator<FanfouService>();
  bool _authorizing = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.addFanfouAccount),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.l10n.authorizeFanfouDescription),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _authorizing ? null : () => _initializeAuthorization(context),
              child: _authorizing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(context.l10n.authorize),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _initializeAuthorization(BuildContext context) async {
    var scaffoldMessengerState = ScaffoldMessenger.of(context);
    var navigator = Navigator.of(context);
    setState(() => _authorizing = true);
    try {
      await _fanfouService.authorize((url) => openAuthUrl(context, url));
      Util.showInfo(scaffoldMessengerState, context.l10n.authorizationSuccessful);
      navigator.pop();
    } catch (e) {
      Util.showError(scaffoldMessengerState, context.l10n.authorizationFailed(e.toString()));
    } finally {
      if (mounted) setState(() => _authorizing = false);
    }
  }
}
