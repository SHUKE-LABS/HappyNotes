import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:happy_notes/services/seq_logger.dart';
import 'package:provider/provider.dart';
import 'package:happy_notes/screens/settings/ember_sync_settings.dart';
import 'package:happy_notes/screens/settings/mastodon_sync_settings.dart';
import 'package:happy_notes/screens/settings/fanfou_sync_settings.dart';
import 'package:happy_notes/screens/settings/settings_controller.dart';
import 'package:happy_notes/screens/settings/telegram_sync_settings.dart';
import 'package:happy_notes/screens/settings/profile_page.dart';
import 'package:happy_notes/screens/settings/delete_account_page.dart';
import 'package:happy_notes/entities/user.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/providers/entitlement_provider.dart';
import 'package:happy_notes/providers/locale_provider.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';

import '../../app_config.dart';
import '../../app_constants.dart';
import '../../dependency_injection.dart';
import '../../utils/timezone_helper.dart';
import '../components/timezone_dropdown_item.dart';
import '../trash_bin/trash_bin_page.dart';
import '../../screens/subscription/subscription_paywall.dart';
import '../../widgets/entitlement_status_card.dart';

class Settings extends StatefulWidget {
  final VoidCallback? onLogout;

  const Settings({super.key, this.onLogout});

  @override
  SettingsState createState() => SettingsState();
}

class SettingsState extends State<Settings> {
  final SettingsController _settingsController = locator<SettingsController>();
  User? _currentUser;
  bool _isLoadingAvatar = true;
  PackageInfo? _packageInfo;

  @override
  void initState() {
    super.initState();
    _fetchUserInfoForAvatar();
    _loadPackageInfo();
  }

  Future<void> _loadPackageInfo() async {
    if (kIsWeb) return;

    try {
      final packageInfo = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() {
          _packageInfo = packageInfo;
        });
      }
    } catch (e, stackTrace) {
      SeqLogger.warning('Error loading package information: $e', e, stackTrace);
    }
  }

  Future<void> _fetchUserInfoForAvatar() async {
    // Don't fetch user info if not authenticated
    final authProvider = context.read<AuthProvider>();
    if (!authProvider.isAuthenticated) {
      if (mounted) {
        setState(() {
          _isLoadingAvatar = false;
          _currentUser = null;
        });
      }
      return;
    }

    setState(() {
      _isLoadingAvatar = true;
    });
    try {
      final user = await AccountApi.getMyInformation();
      if (mounted) {
        setState(() {
          _currentUser = user;
          _isLoadingAvatar = false;
        });
      }
    } catch (e) {
      SeqLogger.severe("Error fetching user info for avatar: $e");
      if (mounted) {
        setState(() {
          _isLoadingAvatar = false;
        });
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = happyColors(context);
    final localeProvider = context.watch<LocaleProvider?>();
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settings),
        actions: [
          _isLoadingAvatar
              ? const Padding(
                  padding: EdgeInsets.all(8.0),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton(
                  icon: (_currentUser?.gravatar != null &&
                          _currentUser!.gravatar.isNotEmpty)
                      ? CircleAvatar(
                          radius: 18,
                          backgroundImage: NetworkImage(_currentUser!.gravatar),
                          onBackgroundImageError: (_, __) {},
                          backgroundColor: colors.line,
                        )
                      : CircleAvatar(
                          radius: 18,
                          backgroundColor: colors.line,
                          child: const Icon(Icons.person, size: 18),
                        ),
                  tooltip: l10n.profile,
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) => const ProfilePage()),
                    );
                  },
                ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 12),
        child: ListView(
          children: [
            ListTile(
              title: Text(l10n.pageSize),
              subtitle: Text(l10n.notesPerPage),
              trailing: DropdownButton<int>(
                value: AppConfig.pageSize,
                onChanged: (int? newValue) async {
                  if (newValue == null) return;
                  final result = await _settingsController.save(
                      context, AppConstants.pageSize, newValue.toString());
                  if (result && mounted) {
                    setState(() {});
                  }
                },
                items: <int>[10, 20, 30, 40, 50, 60].map<DropdownMenuItem<int>>(
                  (int value) {
                    return DropdownMenuItem<int>(
                      value: value,
                      child: Text(value.toString()),
                    );
                  },
                ).toList(),
              ),
            ),
            ListTile(
              title: Text(l10n.appLanguage),
              subtitle: Text(
                localeProvider?.isAutoDetectMode ?? true
                    ? l10n.systemLanguage
                    : localeProvider?.locale.languageCode == 'zh'
                        ? l10n.simplifiedChinese
                        : l10n.english,
              ),
              trailing: DropdownButton<Locale>(
                value: localeProvider?.isAutoDetectMode ?? true
                    ? const Locale('system')
                    : localeProvider?.locale ?? const Locale('en'),
                items: [
                  DropdownMenuItem(
                    value: const Locale('system'),
                    child: Text(l10n.systemLanguage),
                  ),
                  DropdownMenuItem(
                    value: const Locale('en'),
                    child: Text(l10n.english),
                  ),
                  DropdownMenuItem(
                    value: const Locale('zh'),
                    child: Text(l10n.simplifiedChinese),
                  ),
                ],
                onChanged: (locale) async {
                  if (locale == null) return;
                  if (locale.languageCode == 'system') {
                    await localeProvider?.resetToSystemLocale();
                  } else {
                    await localeProvider?.changeLocale(locale);
                  }
                },
              ),
            ),
            ListTile(
              title: Text(l10n.timezone),
              trailing: SizedBox(
                width: 245,
                child: TimezoneDropdownItem(
                  items: TimezoneHelper.timezones,
                  value: AppConfig.timezone,
                  onChanged: (String? newValue) async {
                    if (newValue != null) {
                      final result = await _settingsController.save(
                          context, AppConstants.timezone, newValue);
                      if (result && mounted) {
                        setState(() {});
                      }
                    }
                  },
                ),
              ),
            ),
            ListTile(
              title: Text(l10n.markdown),
              subtitle: Text(l10n.formatNotesWithMarkdown),
              trailing: Switch(
                value: AppConfig.markdownIsEnabled,
                onChanged: (bool newValue) async {
                  final result = await _settingsController.save(context,
                      AppConstants.markdownIsEnabled, newValue ? "1" : "0");
                  if (result && mounted) {
                    setState(() {});
                  }
                },
              ),
            ),
            ListTile(
              title: Text(l10n.privateNotesByDefault),
              subtitle: Text(l10n.newNotesPrivate),
              trailing: Switch(
                value: AppConfig.privateNoteOnlyIsEnabled,
                onChanged: (bool newValue) async {
                  final result = await _settingsController.save(
                      context,
                      AppConstants.privateNoteOnlyIsEnabled,
                      newValue ? "1" : "0");
                  if (result && mounted) {
                    setState(() {});
                  }
                },
              ),
            ),
            ListTile(
              title: Text(l10n.telegramSync),
              subtitle: Text(l10n.syncNotesToTelegram),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const TelegramSyncSettings()),
                );
              },
            ),
            ListTile(
              title: Text(l10n.mastodonSync),
              subtitle: Text(l10n.syncNotesToMastodon),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const MastodonSyncSettings()),
                );
              },
            ),
            ListTile(
              title: Text(l10n.fanfouSync),
              subtitle: Text(l10n.syncNotesToFanfou),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const FanfouSyncSettings()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.sync),
              title: Text(l10n.emberSync),
              subtitle: Text(l10n.syncPublicNotesToEmber),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const EmberSyncSettings(),
                  ),
                );
              },
            ),
            Builder(
              builder: (context) {
                final provider = Provider.of<EntitlementProvider?>(context);
                return EntitlementStatusCard(
                  status: provider?.status,
                  isLoading: provider?.isLoading ?? false,
                  errorMessage: provider?.errorMessage,
                  errorKind: provider?.errorKind,
                  onRetry: provider == null
                      ? null
                      : () {
                          provider.refreshStatus();
                        },
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const SubscriptionPaywall()),
                    );
                  },
                );
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: Text(l10n.trashBin),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const TrashBinPage()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.person_remove_outlined),
              title: Text(l10n.deleteAccount),
              subtitle: Text(l10n.permanentlyDeleteAccountAndNotes),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const DeleteAccountPage()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.contact_support),
              title: Text(l10n.contactUs),
              subtitle: Text(l10n.getHelpAndSupport),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showContactDialog(context),
            ),
            const SizedBox(height: 32),
            Center(
              child: Text(
                _packageInfo == null
                    ? l10n.version(AppConfig.version)
                    : l10n.version(
                        '${_packageInfo!.version} (${_packageInfo!.buildNumber}) · ${AppConfig.version}',
                      ),
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(fontSize: 16, color: colors.muted),
              ),
            ),
            const SizedBox(height: 32),
            Center(
              child: ElevatedButton(
                onPressed: () async {
                  final authProvider = context.read<AuthProvider>();
                  await authProvider.logout();
                  // Navigation will be handled automatically by InitialPage Consumer<AuthProvider>
                  // No need to call widget.onLogout
                },
                child: Text(l10n.logout),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showContactDialog(BuildContext context) {
    final colors = happyColors(context);
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: HappyTheme.sheetRadius),
      builder: (context) => Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colors.line,
                borderRadius: HappyTheme.compactRadius,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              context.l10n.contactUs,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 20),
            ListTile(
              leading: const Icon(Icons.code),
              title: Text(context.l10n.githubRepository),
              subtitle: Text(context.l10n.sourceCodeAndIssueTracking),
              onTap: () => _launchGitHub(context),
            ),
            ListTile(
              leading: const Icon(Icons.telegram),
              title: Text(context.l10n.telegramSupport),
              subtitle: Text(context.l10n.joinSupportGroup),
              onTap: () => _launchTelegram(context),
            ),
            ListTile(
              leading: const Icon(Icons.email),
              title: Text(context.l10n.emailSupport),
              // The support address is deliberately untranslated.
              subtitle: const Text('weizhong2004@gmail.com'),
              onTap: () => _launchEmail(context),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Future<void> _launchGitHub(BuildContext context) async {
    const url = 'https://github.com/shukebeta/HappyNotes';
    try {
      await launchUrlString(url, mode: LaunchMode.externalApplication);
      if (context.mounted) Navigator.pop(context);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  context.l10n.errorLaunchingService('GitHub', e.toString()))),
        );
      }
    }
  }

  Future<void> _launchTelegram(BuildContext context) async {
    const url = 'https://t.me/happynotes_support';
    try {
      await launchUrlString(url, mode: LaunchMode.externalApplication);
      if (context.mounted) Navigator.pop(context);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(context.l10n
                  .errorLaunchingService('Telegram', e.toString()))),
        );
      }
    }
  }

  Future<void> _launchEmail(BuildContext context) async {
    const url = 'mailto:weizhong2004@gmail.com?subject=Happy%20Notes%20Support';
    try {
      await launchUrlString(url);
      if (context.mounted) Navigator.pop(context);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(context.l10n
                  .errorLaunchingService('email client', e.toString()))),
        );
      }
    }
  }
}
