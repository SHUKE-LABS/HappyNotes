import 'package:flutter/material.dart';
import 'package:happy_notes/screens/settings/profile_controller.dart';
import 'package:provider/provider.dart';
import 'package:happy_notes/screens/settings/change_password_page.dart';
import 'package:happy_notes/utils/util.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/theme/happy_colors.dart';

typedef ProfileUrlLauncher = Future<bool> Function(String url, LaunchMode mode);

class ProfilePage extends StatelessWidget {
  final ProfileController? controller;
  final ProfileUrlLauncher? urlLauncher;

  const ProfilePage({super.key, this.controller, this.urlLauncher});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => controller ?? ProfileController(),
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.profile),
        ),
        body: Consumer<ProfileController>(
          builder: (context, controller, child) {
            if (controller.isLoading) {
              return const Center(child: CircularProgressIndicator());
            }

            if (controller.errorMessage != null) {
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
                        leading: CircleAvatar(
                          radius: 30,
                          backgroundImage: NetworkImage(user.gravatar),
                          onBackgroundImageError: (_, __) {},
                          backgroundColor: happyColors(context).line,
                        ),
                        title: Text(user.username,
                            style: Theme.of(context).textTheme.titleLarge),
                        subtitle: Text(user.email),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: Icon(Icons.image_outlined,
                            color: happyColors(context).accent),
                        title: Text(context.l10n.setUpAvatar),
                        subtitle: Text(context.l10n.gravatarSubtitle),
                        trailing: const Icon(Icons.open_in_new),
                        onTap: () => _launchGravatar(context),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: Icon(Icons.password,
                            color: happyColors(context).accent),
                        title: Text(context.l10n.changePassword),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          final result = await Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) =>
                                    ChangePasswordPage(controller: controller)),
                          );

                          if (result == true && context.mounted) {
                            Util.showInfo(
                              ScaffoldMessenger.of(context),
                              context.l10n.passwordChangedSuccessfully,
                            );
                          }
                        },
                      ),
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

  Future<void> _launchGravatar(BuildContext context) async {
    const url = 'https://gravatar.com';
    try {
      final launch = urlLauncher ??
          (String value, LaunchMode mode) => launchUrlString(value, mode: mode);
      final launched = await launch(url, LaunchMode.externalApplication);
      if (!launched) {
        throw StateError('launchUrlString returned false');
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(context.l10n.couldNotLaunchGravatar(e.toString()))),
        );
      }
    }
  }
}
