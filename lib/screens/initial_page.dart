import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:happy_notes/screens/main_menu.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'account/login.dart';
import '../l10n/localizations.dart';
import '../widgets/state_message.dart';

class InitialPage extends StatefulWidget {
  const InitialPage({super.key});

  @override
  InitialPageState createState() => InitialPageState();
}

class InitialPageState extends State<InitialPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Consumer<AuthProvider>(
        builder: (context, authProvider, child) {
          // Show loading while AuthProvider is initializing
          if (!authProvider.isInitialized || authProvider.isLoading) {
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

          // Show error if there's an authentication error
          if (authProvider.error != null) {
            return StateMessage(
              variant: StateMessageVariant.error,
              title: context.l10n.authenticationError,
              subtitle: authProvider.error!,
              actionLabel: context.l10n.retry,
              onAction: authProvider.retryAuth,
            );
          }

          // Following new_words AuthWrapper pattern: simple state-based navigation
          if (authProvider.isAuthenticated) {
            return const MainMenu();
          } else {
            return Login(title: context.l10n.login);
          }
        },
      ),
    );
  }
}
