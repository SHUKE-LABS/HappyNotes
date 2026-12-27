import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, kIsWeb;
import 'package:dio/dio.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:happy_notes/services/seq_logger.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:provider/provider.dart';
import 'package:happy_notes/screens/settings/ember_sync_settings.dart';
import 'package:happy_notes/screens/settings/mastodon_sync_settings.dart';
import 'package:happy_notes/screens/settings/fanfou_sync_settings.dart';
import 'package:happy_notes/screens/settings/settings_controller.dart';
import 'package:happy_notes/screens/settings/telegram_sync_settings.dart';
import 'package:happy_notes/screens/settings/profile_controller.dart';
import 'package:happy_notes/screens/settings/profile_page.dart';
import 'package:happy_notes/screens/settings/delete_account_page.dart';
import 'package:happy_notes/screens/settings/export_notes_page.dart';
import 'package:happy_notes/entities/user.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/providers/entitlement_provider.dart';
import 'package:happy_notes/providers/locale_provider.dart';
import 'package:happy_notes/providers/theme_mode_provider.dart';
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
import '../../widgets/download_qr.dart';
import '../../widgets/entitlement_status_card.dart';
import '../../widgets/store_badges.dart';

typedef SettingsUrlLauncher = Future<bool> Function(
    String url, LaunchMode mode);

class Settings extends StatefulWidget {
  final VoidCallback? onLogout;
  final bool isWeb;
  final TargetPlatform? platform;
  final SettingsUrlLauncher? urlLauncher;
  final ProfileController? profileController;
  final AccountApi? accountApi;

  const Settings({
    super.key,
    this.onLogout,
    this.isWeb = kIsWeb,
    this.platform,
    this.urlLauncher,
    this.profileController,
    this.accountApi,
  });

  @override
  SettingsState createState() => SettingsState();
}

class SettingsState extends State<Settings> {
  final SettingsController _settingsController = locator<SettingsController>();
  User? _currentUser;
  bool _isSendingVerificationEmail = false;
  String? _verificationEmailFeedback;
  bool _verificationEmailFeedbackIsError = false;
  PackageInfo? _packageInfo;

  AccountApi get _accountApi => widget.accountApi ?? locator<AccountApi>();

  @override
  void initState() {
    super.initState();
    _fetchUserInfo();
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

  Future<void> _fetchUserInfo() async {
    // Don't fetch user info if not authenticated
    final authProvider = context.read<AuthProvider>();
    if (!authProvider.isAuthenticated) {
      if (mounted) {
        setState(() {
          _currentUser = null;
        });
      }
      return;
    }

    try {
      final user = await _accountApi.getMyInformation();
      if (mounted) {
        setState(() {
          _currentUser = user;
        });
      }
    } catch (e) {
      SeqLogger.severe("Error fetching user info: $e");
    }
  }

  Future<void> _sendVerificationEmail(User user) async {
    if (_isSendingVerificationEmail) return;

    setState(() {
      _isSendingVerificationEmail = true;
      _verificationEmailFeedback = null;
      _verificationEmailFeedbackIsError = false;
    });

    try {
      await _accountApi.sendVerificationEmail();
      if (!mounted) return;
      setState(() {
        _verificationEmailFeedback =
            context.l10n.verificationEmailSentTo(user.email);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _verificationEmailFeedback = _apiErrorMessage(
          error,
          fallback: context.l10n.verificationEmailSendFailed,
        );
        _verificationEmailFeedbackIsError = true;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSendingVerificationEmail = false;
        });
      }
    }
  }

  String _apiErrorMessage(Object error, {required String fallback}) {
    dynamic result;
    if (error is ApiException) {
      result = error.apiResult;
    } else if (error is DioException) {
      result = error.response?.data;
    }

    if (result is Map) {
      final message = result['message'];
      if (message != null && message.toString().trim().isNotEmpty) {
        return message.toString();
      }
    }

    return fallback;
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
    final themeModeProvider = context.watch<ThemeModeProvider?>();
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settings),
        actions: [
          IconButton(
            icon: const Icon(Icons.person),
            tooltip: l10n.profile,
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (context) =>
                        ProfilePage(controller: widget.profileController)),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 24),
        children: [
          _settingsCard(
            children: [
              if (_currentUser != null && !_currentUser!.emailVerified)
                _verificationEmailSetting(
                  l10n: l10n,
                  colors: colors,
                  user: _currentUser!,
                ),
              ListTile(
                leading: Icon(Icons.view_list_outlined, color: colors.accent),
                title: Text(l10n.pageSize),
                subtitle: Text(l10n.notesPerPage),
                trailing: DropdownButton<int>(
                  value: AppConfig.pageSize,
                  underline: const SizedBox.shrink(),
                  iconEnabledColor: colors.accent,
                  onChanged: (int? newValue) async {
                    if (newValue == null) return;
                    final result = await _settingsController.save(
                        context, AppConstants.pageSize, newValue.toString());
                    if (result && mounted) {
                      setState(() {});
                    }
                  },
                  items:
                      <int>[10, 20, 30, 40, 50, 60].map<DropdownMenuItem<int>>(
                    (int value) {
                      return DropdownMenuItem<int>(
                        value: value,
                        child: Text(value.toString()),
                      );
                    },
                  ).toList(),
                ),
              ),
              _languageSetting(
                l10n: l10n,
                colors: colors,
                localeProvider: localeProvider,
              ),
              _themeModeSetting(
                l10n: l10n,
                colors: colors,
                themeModeProvider: themeModeProvider,
              ),
              _timezoneSetting(l10n: l10n, colors: colors),
              ListTile(
                leading: Icon(Icons.edit_note, color: colors.accent),
                title: Text(l10n.markdown),
                subtitle: Text(l10n.formatNotesWithMarkdown),
                trailing: Switch(
                  value: AppConfig.markdownIsEnabled,
                  activeThumbColor: colors.accent,
                  onChanged: (bool newValue) async {
                    final result = await _settingsController.save(context,
                        AppConstants.markdownIsEnabled, newValue ? '1' : '0');
                    if (result && mounted) {
                      setState(() {});
                    }
                  },
                ),
              ),
              ListTile(
                leading: Icon(Icons.lock_outline, color: colors.accent),
                title: Text(l10n.privateNotesByDefault),
                subtitle: Text(l10n.newNotesPrivate),
                trailing: Switch(
                  value: AppConfig.privateNoteOnlyIsEnabled,
                  activeThumbColor: colors.accent,
                  onChanged: (bool newValue) async {
                    final result = await _settingsController.save(
                        context,
                        AppConstants.privateNoteOnlyIsEnabled,
                        newValue ? '1' : '0');
                    if (result && mounted) {
                      setState(() {});
                    }
                  },
                ),
              ),
            ],
          ),
          _settingsCard(
            children: [
              ListTile(
                leading: Icon(Icons.telegram, color: colors.accent),
                title: Text(l10n.telegramSync),
                subtitle: Text(l10n.syncNotesToTelegram),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => const TelegramSyncSettings()),
                  );
                },
              ),
              ListTile(
                leading: Icon(Icons.public, color: colors.accent),
                title: Text(l10n.mastodonSync),
                subtitle: Text(l10n.syncNotesToMastodon),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => const MastodonSyncSettings()),
                  );
                },
              ),
              ListTile(
                leading: Icon(Icons.forum_outlined, color: colors.accent),
                title: Text(l10n.fanfouSync),
                subtitle: Text(l10n.syncNotesToFanfou),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => const FanfouSyncSettings()),
                  );
                },
              ),
              ListTile(
                leading: Icon(Icons.sync, color: colors.accent),
                title: Text(l10n.emberSync),
                subtitle: Text(l10n.syncPublicNotesToEmber),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const EmberSyncSettings(),
                    ),
                  );
                },
              ),
              ListTile(
                leading: Icon(Icons.history, color: colors.accent),
                title: Text(l10n.importHistory),
                subtitle: Text(l10n.importHistoryDescription),
                trailing: Icon(
                    widget.isWeb ? Icons.chevron_right : Icons.open_in_new),
                onTap: () => _openImportHistory(context),
              ),
              ListTile(
                leading: Icon(Icons.archive_outlined, color: colors.accent),
                title: Text(l10n.exportNotes),
                subtitle: Text(l10n.exportNotesDescription),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => ExportNotesPage(
                            accountApi: _accountApi, isWeb: widget.isWeb)),
                  );
                },
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Builder(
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
          ),
          _settingsCard(
            children: [
              if (widget.isWeb && StoreBadges.hasConfiguredUrl)
                ListTile(
                  leading: Icon(Icons.download_outlined, color: colors.accent),
                  title: Text(l10n.getTheApp),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _showGetAppSheet(context),
                ),
              ListTile(
                leading: Icon(Icons.delete_outline, color: colors.accent),
                title: Text(l10n.trashBin),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => const TrashBinPage()),
                  );
                },
              ),
              ListTile(
                leading:
                    Icon(Icons.person_remove_outlined, color: colors.danger),
                title: Text(l10n.deleteAccount),
                subtitle: Text(l10n.permanentlyDeleteAccountAndNotes),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) =>
                            DeleteAccountPage(accountApi: _accountApi)),
                  );
                },
              ),
              ListTile(
                leading: Icon(Icons.contact_support, color: colors.accent),
                title: Text(l10n.contactUs),
                subtitle: Text(l10n.getHelpAndSupport),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showContactDialog(context),
              ),
            ],
          ),
          const SizedBox(height: 14),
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
          const SizedBox(height: 20),
          Center(
            child: ElevatedButton.icon(
              icon: const Icon(Icons.logout),
              onPressed: () async {
                final authProvider = context.read<AuthProvider>();
                await authProvider.logout();
                widget.onLogout?.call();
              },
              label: Text(l10n.logout),
            ),
          ),
        ],
      ),
    );
  }

  Widget _verificationEmailSetting({
    required AppLocalizations l10n,
    required HappyColors colors,
    required User user,
  }) {
    return ListTile(
      leading: Icon(Icons.mark_email_unread_outlined, color: colors.accent),
      title: Text(l10n.verifyEmail),
      subtitle: Text(
        _verificationEmailFeedback ?? l10n.emailNotVerified,
        style: _verificationEmailFeedbackIsError
            ? TextStyle(color: colors.danger)
            : null,
      ),
      trailing: _isSendingVerificationEmail
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.send_outlined),
      onTap: _isSendingVerificationEmail
          ? null
          : () => _sendVerificationEmail(user),
    );
  }

  Widget _settingsCard({required List<Widget> children}) {
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          for (var index = 0; index < children.length; index++) ...[
            if (index > 0) const Divider(height: 1, indent: 16, endIndent: 16),
            children[index],
          ],
        ],
      ),
    );
  }

  Widget _timezoneSetting({
    required AppLocalizations l10n,
    required HappyColors colors,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final dropdown = TimezoneDropdownItem(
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
        );

        if (constraints.maxWidth < 480) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.schedule, color: colors.accent),
                    const SizedBox(width: 16),
                    Text(l10n.timezone),
                  ],
                ),
                const SizedBox(height: 8),
                dropdown,
              ],
            ),
          );
        }

        return ListTile(
          leading: Icon(Icons.schedule, color: colors.accent),
          title: Text(l10n.timezone),
          trailing: SizedBox(width: 245, child: dropdown),
        );
      },
    );
  }

  Widget _themeModeSetting({
    required AppLocalizations l10n,
    required HappyColors colors,
    required ThemeModeProvider? themeModeProvider,
  }) {
    final themeMode = themeModeProvider?.themeMode ?? ThemeMode.system;
    final subtitle = switch (themeMode) {
      ThemeMode.light => l10n.lightTheme,
      ThemeMode.dark => l10n.darkTheme,
      ThemeMode.system => l10n.systemTheme,
    };

    return _dropdownSetting(
      colors: colors,
      icon: Icons.palette_outlined,
      title: l10n.theme,
      subtitle: subtitle,
      dropdownBuilder: (isNarrow) => DropdownButton<ThemeMode>(
        value: themeMode,
        isExpanded: isNarrow,
        underline: const SizedBox.shrink(),
        iconEnabledColor: colors.accent,
        items: [
          DropdownMenuItem(
            value: ThemeMode.system,
            child: Text(l10n.systemTheme),
          ),
          DropdownMenuItem(
            value: ThemeMode.light,
            child: Text(l10n.lightTheme),
          ),
          DropdownMenuItem(
            value: ThemeMode.dark,
            child: Text(l10n.darkTheme),
          ),
        ],
        onChanged: themeModeProvider == null
            ? null
            : (mode) async {
                if (mode != null) {
                  await themeModeProvider.changeThemeMode(mode);
                }
              },
      ),
    );
  }

  Widget _languageSetting({
    required AppLocalizations l10n,
    required HappyColors colors,
    required LocaleProvider? localeProvider,
  }) {
    final subtitle = localeProvider?.isAutoDetectMode ?? true
        ? l10n.systemLanguage
        : localeProvider?.locale.languageCode == 'zh'
            ? l10n.simplifiedChinese
            : l10n.english;

    return _dropdownSetting(
      colors: colors,
      icon: Icons.language,
      title: l10n.appLanguage,
      subtitle: subtitle,
      dropdownBuilder: (isNarrow) => DropdownButton<Locale>(
        value: localeProvider?.isAutoDetectMode ?? true
            ? const Locale('system')
            : localeProvider?.locale ?? const Locale('en'),
        isExpanded: isNarrow,
        underline: const SizedBox.shrink(),
        iconEnabledColor: colors.accent,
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
    );
  }

  Widget _dropdownSetting({
    required HappyColors colors,
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget Function(bool isNarrow) dropdownBuilder,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 480;
        final dropdown = dropdownBuilder(isNarrow);

        if (isNarrow) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, color: colors.accent),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title),
                          Text(subtitle),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                dropdown,
              ],
            ),
          );
        }

        return ListTile(
          leading: Icon(icon, color: colors.accent),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: dropdown,
        );
      },
    );
  }

  /// The import page exists only in the web app, so other platforms open it in
  /// the browser.
  Future<void> _openImportHistory(BuildContext context) async {
    if (widget.isWeb) {
      await Navigator.pushNamed(context, '/import');
      return;
    }
    await _openUrl(
      context,
      context.l10n.importHistory,
      '${AppConfig.webBaseUrl}/import',
      LaunchMode.externalApplication,
    );
  }

  void _showContactDialog(BuildContext context) {
    final colors = happyColors(context);
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: HappyTheme.sheetRadius),
      builder: (context) => Container(
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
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
      ),
    );
  }

  void _showGetAppSheet(BuildContext context) {
    final colors = happyColors(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: HappyTheme.sheetRadius),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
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
                  sheetContext.l10n.getTheApp,
                  style: Theme.of(sheetContext).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                StoreBadges(
                  isWeb: widget.isWeb,
                  showBoth: true,
                  onOpen: (url, label) => _launchService(
                    sheetContext,
                    label,
                    url,
                    LaunchMode.externalApplication,
                  ),
                ),
                DownloadQr(isWeb: widget.isWeb, platform: widget.platform),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _launchGitHub(BuildContext context) async {
    const url = 'https://github.com/shukebeta/HappyNotes';
    await _launchService(
        context, 'GitHub', url, LaunchMode.externalApplication);
  }

  Future<void> _launchTelegram(BuildContext context) async {
    const url = 'https://t.me/happynotes_support';
    await _launchService(
        context, 'Telegram', url, LaunchMode.externalApplication);
  }

  Future<void> _launchEmail(BuildContext context) async {
    const url = 'mailto:weizhong2004@gmail.com?subject=Happy%20Notes%20Support';
    await _launchService(
        context, 'email client', url, LaunchMode.platformDefault);
  }

  /// Opens [url] from a bottom sheet and closes the sheet on success.
  Future<void> _launchService(
    BuildContext context,
    String service,
    String url,
    LaunchMode mode,
  ) async {
    final opened = await _openUrl(context, service, url, mode);
    if (opened && context.mounted) Navigator.pop(context);
  }

  /// Returns whether [url] opened. Shows a message naming [service] if not.
  Future<bool> _openUrl(
    BuildContext context,
    String service,
    String url,
    LaunchMode mode,
  ) async {
    try {
      final launch = widget.urlLauncher ??
          (String value, LaunchMode launchMode) =>
              launchUrlString(value, mode: launchMode);
      final launched = await launch(url, mode);
      if (!launched) {
        throw StateError('launchUrlString returned false');
      }
      return true;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  context.l10n.errorLaunchingService(service, e.toString()))),
        );
      }
      return false;
    }
  }
}
