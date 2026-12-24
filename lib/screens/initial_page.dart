import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:happy_notes/screens/main_menu.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'account/login.dart';
import '../l10n/localizations.dart';
import '../widgets/state_message.dart';

class InitialPage extends StatefulWidget {
  final GlobalKey<MainMenuState>? mainMenuKey;
  final VoidCallback? onAuthenticatedShellReady;

  const InitialPage({
    super.key,
    this.mainMenuKey,
    this.onAuthenticatedShellReady,
  });

  @override
  InitialPageState createState() => InitialPageState();
}

class InitialPageState extends State<InitialPage> {
  bool _shellReadyNotificationScheduled = false;

  void _scheduleAuthenticatedShellReady() {
    if (widget.onAuthenticatedShellReady == null ||
        _shellReadyNotificationScheduled) {
      return;
    }

    _shellReadyNotificationScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onAuthenticatedShellReady!.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Consumer<AuthProvider>(
        builder: (context, authProvider, child) {
          // Only the session restore replaces the page. Login and MainMenu stay
          // mounted while a submitted action runs or fails, so they keep their
          // state.
          if (!authProvider.isInitialized) {
            _shellReadyNotificationScheduled = false;
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(context.l10n.validatingSession),
                ],
              ),
            );
          }

          final sessionError = authProvider.sessionError;
          if (sessionError != null) {
            _shellReadyNotificationScheduled = false;
            return StateMessage(
              variant: StateMessageVariant.error,
              title: context.l10n.authenticationError,
              subtitle: sessionError,
              actionLabel: context.l10n.retry,
              onAction: authProvider.retryAuth,
            );
          }

          // Following new_words AuthWrapper pattern: simple state-based navigation
          if (authProvider.isAuthenticated) {
            _scheduleAuthenticatedShellReady();
            return MainMenu(key: widget.mainMenuKey);
          } else {
            _shellReadyNotificationScheduled = false;
            return Login(title: context.l10n.login);
          }
        },
      ),
    );
  }
}
