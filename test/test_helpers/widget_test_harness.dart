import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/providers/tag_notes_provider.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/providers/trash_provider.dart';
import 'package:happy_notes/providers/app_state_provider.dart';
import 'package:happy_notes/services/apple_auth_service.dart';
import 'package:happy_notes/apis/notes_api.dart';
import 'package:get_it/get_it.dart';
import 'package:dio/dio.dart';
import 'mock_notes_api.dart';
import 'mock_dio.dart';
import 'seq_logger_setup.dart';

void registerTestMocks() {
  final sl = GetIt.instance;
  if (sl.isRegistered<NotesApi>()) {
    sl.unregister<NotesApi>();
  }
  sl.registerLazySingleton<NotesApi>(() => MockNotesApi());
  if (sl.isRegistered<Dio>()) {
    sl.unregister<Dio>();
  }
  sl.registerLazySingleton<Dio>(() => MockDio());
}

/// Initializes DI and wraps [child] in the full provider tree as in main.dart.
/// Use in widget tests to ensure all dependencies are registered.
///
/// Set [wrapInMaterialApp] to false when [child] is the whole app and the test
/// sets the platform's start route, because an outer [MaterialApp] reads that
/// route too.
Widget buildWidgetTestHarness(
  Widget child, {
  AppleAuthService? appleAuthService,
  bool wrapInMaterialApp = true,
}) {
  di.init();
  setupSeqLoggerForTesting();
  if (appleAuthService != null) {
    if (di.locator.isRegistered<AppleAuthService>()) {
      di.locator.unregister<AppleAuthService>();
    }
    di.locator.registerSingleton<AppleAuthService>(appleAuthService);
  }
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AuthProvider()),
      ChangeNotifierProvider(
        create: (_) => NotesProvider(di.locator(), di.locator()),
      ),
      ChangeNotifierProvider(
        create: (_) => SearchProvider(di.locator()),
      ),
      ChangeNotifierProvider(
        create: (_) => TagNotesProvider(di.locator()),
      ),
      ChangeNotifierProvider(create: (_) => MemoriesProvider(di.locator())),
      ChangeNotifierProvider(create: (_) => TrashProvider(di.locator())),
      ChangeNotifierProvider<AppStateProvider>(
        lazy: false,
        create: (context) => AppStateProvider(
          Provider.of<AuthProvider>(context, listen: false),
          Provider.of<NotesProvider>(context, listen: false),
          Provider.of<SearchProvider>(context, listen: false),
          Provider.of<TagNotesProvider>(context, listen: false),
          Provider.of<MemoriesProvider>(context, listen: false),
          Provider.of<TrashProvider>(context, listen: false),
        ),
      ),
    ],
    child: wrapInMaterialApp ? MaterialApp(home: child) : child,
  );
}
