import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:happy_notes/services/seq_logger.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/providers/tag_notes_provider.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/providers/trash_provider.dart';
import 'package:happy_notes/providers/linked_notes_provider.dart';
import 'package:happy_notes/providers/app_state_provider.dart';
import 'package:happy_notes/providers/entitlement_provider.dart';
import 'package:happy_notes/providers/locale_provider.dart';
import 'package:happy_notes/providers/theme_mode_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/initial_page.dart';
import 'package:happy_notes/screens/main_menu.dart';
import 'package:happy_notes/screens/navigation/bottom_navigation.dart';
import 'package:happy_notes/screens/new_note/new_note.dart';
import 'package:happy_notes/services/note_update_coordinator.dart';
import 'package:happy_notes/services/account_service.dart';
import 'package:happy_notes/services/client_version_update_service.dart';
import 'package:happy_notes/widgets/client_version_update_dialog.dart';
import 'package:happy_notes/widgets/session_ended_dialog.dart';
import 'package:quick_actions/quick_actions.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'dart:io' show Platform;

import 'app_config.dart';
import 'utils/client_platform.dart';
import 'utils/app_route.dart';
import 'utils/popup_route_observer.dart';
import 'utils/timezone_helper.dart';
import 'l10n/localizations.dart';
import 'theme/happy_theme.dart';
import 'services/clipboard_service.dart';

void main() async {
  // Ensure Flutter binding is initialized
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize dependencies
  di.init();

  // Resolve the system/manual language before the first frame so a Chinese
  // user does not briefly see the English fallback UI.
  final localeProvider = LocaleProvider();
  await localeProvider.initialize();
  final themeModeProvider = ThemeModeProvider();
  await themeModeProvider.initialize();

  // Load environment variables
  await dotenv.load(
    fileName: '.env',
    mergeWith: kIsWeb ? {} : Platform.environment,
  );

  // Initialize logging
  SeqLogger.initialize();

  await di.locator<ClipboardService>().initialize();

  // Native clients keep the existing initialized-before-render behavior. Web
  // starts this load after the first frame below so the asset is not on the
  // critical path for the initial page.
  if (!kIsWeb) {
    await TimezoneHelper.initialize();
  }

  // Disable browser context menu for Flutter web double selection fix
  if (kIsWeb) {
    BrowserContextMenu.disableContextMenu();
  }

  // Run the app with MultiProvider
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<LocaleProvider>(create: (_) => localeProvider),
        ChangeNotifierProvider<ThemeModeProvider>(
          create: (_) => themeModeProvider,
        ),
        // Create individual providers first
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider<EntitlementProvider>(
          create: (context) => EntitlementProvider(
            authProvider: Provider.of<AuthProvider>(context, listen: false),
            entitlementService: di.locator(),
            subscriptionService: di.locator(),
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => NotesProvider(di.locator(), di.locator()),
        ),
        ChangeNotifierProvider(
          create: (_) => SearchProvider(di.locator()),
        ),
        ChangeNotifierProvider(
          create: (_) => TagNotesProvider(di.locator()),
        ),
        ChangeNotifierProvider(
          create: (_) => MemoriesProvider(di.locator()),
        ),
        ChangeNotifierProvider(
          create: (_) => TrashProvider(di.locator()),
        ),
        ChangeNotifierProvider(
          create: (_) => LinkedNotesProvider(di.locator()),
        ),
        // Create AppStateProvider after individual providers - lazy: false to force immediate creation
        ChangeNotifierProvider<AppStateProvider>(
          lazy: false,
          create: (context) {
            SeqLogger.info('Creating AppStateProvider in main.dart');
            final appStateProvider = AppStateProvider(
              Provider.of<AuthProvider>(context, listen: false),
              Provider.of<NotesProvider>(context, listen: false),
              Provider.of<SearchProvider>(context, listen: false),
              Provider.of<TagNotesProvider>(context, listen: false),
              Provider.of<MemoriesProvider>(context, listen: false),
              Provider.of<TrashProvider>(context, listen: false),
            );

            // Register NoteUpdateCoordinator after AppStateProvider is created
            di.locator.registerLazySingleton<NoteUpdateCoordinator>(
              () => NoteUpdateCoordinator(
                appStateProvider: appStateProvider,
              ),
            );

            return appStateProvider;
          },
        ),
      ],
      child: const RepaintBoundary(
        key: ValueKey<String>('e2e-app-boundary'),
        child: HappyNotesApp(),
      ),
    ),
  );

  if (kIsWeb) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(TimezoneHelper.initialize());
    });
  }
}

class HappyNotesApp extends StatefulWidget {
  final ClientVersionUpdateService? clientVersionUpdateService;
  final String? clientPlatformOverride;
  final QuickActions? quickActionsOverride;
  final Widget? home;

  const HappyNotesApp({
    super.key,
    this.clientVersionUpdateService,
    this.clientPlatformOverride,
    this.quickActionsOverride,
    this.home,
  });

  @override
  State<HappyNotesApp> createState() => HappyNotesState();
}

class HappyNotesState extends State<HappyNotesApp> {
  QuickActions? quickActions;
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<MainMenuState> mainMenuKey = GlobalKey<MainMenuState>();
  bool _takeNotePending = false;
  Route<void>? _takeNoteRoute;
  StreamSubscription<void>? _sessionEndedSubscription;
  bool _sessionDialogOpen = false;
  bool _forcedUpdateOpen = false;

  @override
  void dispose() {
    unawaited(_sessionEndedSubscription?.cancel());
    popupRouteObserver.reset();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (di.locator.isRegistered<AccountService>()) {
      _sessionEndedSubscription = di
          .locator<AccountService>()
          .sessionEnded
          .listen((_) => unawaited(_askToSignInAgain()));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_initializeAfterFirstFrame());
      unawaited(_checkForClientUpdate());
    });
  }

  Future<void> _initializeAfterFirstFrame() async {
    final localeProvider = context.read<LocaleProvider?>();
    await localeProvider?.initialize();
    if (!mounted) return;
    initializeQuickActions();
  }

  Future<void> _checkForClientUpdate() async {
    if (!mounted || !_isMobileClient) return;

    final configuredService = widget.clientVersionUpdateService;
    if (configuredService == null &&
        !di.locator.isRegistered<ClientVersionUpdateService>()) {
      return;
    }

    final service =
        configuredService ?? di.locator<ClientVersionUpdateService>();
    final prompt = await service.checkForUpdate();
    if (!mounted || prompt == null) return;

    final navigator = navigatorKey.currentState;
    if (navigator == null) return;

    _forcedUpdateOpen = prompt.isForced;
    await showDialog<void>(
      context: navigator.context,
      barrierDismissible: !prompt.isForced,
      builder: (_) => ClientVersionUpdateDialog(prompt: prompt),
    );

    if (!prompt.isForced && mounted) {
      await service.dismissSoftUpdate(prompt);
    }
  }

  /// Tells the user that the session has ended. Signing out is left to the
  /// user, because it closes every page, also one that is being edited.
  Future<void> _askToSignInAgain() async {
    // Returning to the first route would also close a forced update dialog.
    if (!mounted || _sessionDialogOpen || _forcedUpdateOpen) return;

    final authProvider = context.read<AuthProvider?>();
    final navigator = navigatorKey.currentState;
    if (authProvider == null || navigator == null) return;
    if (!authProvider.isInitialized || !authProvider.isAuthenticated) return;

    _sessionDialogOpen = true;
    final bool? signIn;
    try {
      signIn = await showDialog<bool>(
        context: navigator.context,
        barrierDismissible: false,
        builder: (_) => const SessionEndedDialog(),
      );
    } finally {
      _sessionDialogOpen = false;
    }
    if (signIn != true || !navigator.mounted) return;

    navigator.popUntil((route) => route.isFirst);
    try {
      await authProvider.logout();
    } catch (error, stackTrace) {
      SeqLogger.severe('Failed to sign out after the session ended: $error',
          error, stackTrace);
    }
  }

  bool get _isMobileClient {
    final override = widget.clientPlatformOverride;
    if (override != null) return isMobileClientPlatform(override);
    return !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  }

  void _onAuthenticatedShellReady() {
    _tryOpenPendingTakeNote();
  }

  void _handleQuickAction(String shortcutType) {
    if (shortcutType != 'takeNote') return;

    _takeNotePending = true;
    _tryOpenPendingTakeNote();
  }

  void _tryOpenPendingTakeNote() {
    if (!mounted || !_takeNotePending) return;

    final activeRoute = _takeNoteRoute;
    if (activeRoute != null) {
      if (activeRoute.isActive) {
        // A repeated native delivery must not replace or stack the editor.
        _takeNotePending = false;
        return;
      }
      _takeNoteRoute = null;
    }

    final mainMenu = mainMenuKey.currentState;
    final navigator = navigatorKey.currentState;
    if (mainMenu == null || navigator == null) return;

    _takeNotePending = false;
    mainMenu.switchToPage(indexNotes);

    final route = MaterialPageRoute<void>(
      builder: (context) =>
          NewNote(isPrivate: AppConfig.privateNoteOnlyIsEnabled),
    );
    _takeNoteRoute = route;
    unawaited(
      navigator.push<void>(route).whenComplete(() {
        if (identical(_takeNoteRoute, route)) {
          _takeNoteRoute = null;
        }
      }),
    );
  }

  void initializeQuickActions() {
    final configuredQuickActions = widget.quickActionsOverride;
    if (configuredQuickActions == null &&
        (kIsWeb || !(Platform.isAndroid || Platform.isIOS))) {
      return;
    }

    quickActions = configuredQuickActions ?? const QuickActions();
    final localizations =
        localizationsOf(navigatorKey.currentContext ?? context);
    quickActions!.setShortcutItems([
      ShortcutItem(
        type: 'takeNote',
        localizedTitle: localizations.takeNote,
        icon: 'pencil',
      ),
    ]);

    quickActions!.initialize(_handleQuickAction);
  }

  /// Shows the main menu if already logged in, otherwise the login page.
  Widget _buildHome(BuildContext context) {
    return widget.home ??
        InitialPage(
          mainMenuKey: mainMenuKey,
          onAuthenticatedShellReady: _onAuthenticatedShellReady,
        );
  }

  @override
  Widget build(BuildContext context) {
    final localeProvider = context.watch<LocaleProvider?>();
    final themeModeProvider = context.watch<ThemeModeProvider?>();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      locale: localeProvider?.locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: LocaleProvider.supportedLocales,
      onGenerateTitle: (context) => context.l10n.appTitle,
      theme: HappyTheme.light(bodyFontFamily: AppConfig.fontFamily),
      darkTheme: HappyTheme.dark(bodyFontFamily: AppConfig.fontFamily),
      themeMode: themeModeProvider?.themeMode ?? ThemeMode.system,
      // MaterialApp does not accept `home` together with
      // `onGenerateInitialRoutes`.
      routes: {Navigator.defaultRouteName: _buildHome},
      onGenerateInitialRoutes: (initialRoute) =>
          generateInitialAppRoutes(initialRoute, home: _buildHome),
      onGenerateRoute: generateAppRoute,
      navigatorObservers: [UserSession.routeObserver, popupRouteObserver],
    );
  }
}
