import 'package:flutter/material.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/screens/settings/profile_controller.dart';
import 'package:provider/provider.dart';
import 'package:happy_notes/screens/settings/change_password_page.dart';
import 'package:happy_notes/screens/settings/set_password_page.dart';
import 'package:happy_notes/utils/util.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/theme/happy_colors.dart';

class ProfilePage extends StatelessWidget {
  final ProfileController? controller;

  const ProfilePage({super.key, this.controller});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) =>
          controller ??
          ProfileController(authProvider: context.read<AuthProvider>()),
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.profile),
        ),
        body: Consumer<ProfileController>(
          builder: (context, controller, child) {
            if (controller.isLoading) {
              return const Center(child: CircularProgressIndicator());
            }

            if (controller.errorMessage != null &&
                controller.currentUser == null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        controller.errorMessage ==
                                'Failed to load profile information.'
                            ? context.l10n.failedToLoadProfile
                            : controller.errorMessage!,
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: happyColors(context).danger),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              );
            }

            if (controller.currentUser != null) {
              final user = controller.currentUser!;
              return Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                child: ListView(
                  children: [
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(16),
                        leading: Icon(
                          Icons.person,
                          size: 40,
                          color: happyColors(context).accent,
                        ),
                        title: Text(user.username,
                            style: Theme.of(context).textTheme.titleLarge),
                        subtitle: Text(user.email),
                      ),
                    ),
                    const SizedBox(height: 12),
                    user.hasPassword
                        ? _passwordCard(
                            context,
                            title: context.l10n.changePassword,
                            page: ChangePasswordPage(controller: controller),
                            doneMessage:
                                context.l10n.passwordChangedSuccessfully,
                          )
                        : _passwordCard(
                            context,
                            title: context.l10n.setPassword,
                            page: SetPasswordPage(controller: controller),
                            doneMessage: context.l10n.passwordSetSuccessfully,
                          ),
                  ],
                ),
              );
            }

            return Center(child: Text(context.l10n.somethingWentWrong));
          },
        ),
      ),
    );
  }

  /// Opens [page], and shows [doneMessage] when it pops with true.
  Widget _passwordCard(
    BuildContext context, {
    required String title,
    required Widget page,
    required String doneMessage,
  }) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: Icon(Icons.password, color: happyColors(context).accent),
        title: Text(title),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          final result = await Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => page),
          );

          if (result == true && context.mounted) {
            Util.showInfo(ScaffoldMessenger.of(context), doneMessage);
          }
        },
      ),
    );
  }
}
