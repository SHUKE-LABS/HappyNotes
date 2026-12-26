import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../screens/import/import_page.dart';
import '../services/notes_services.dart';
import 'public_note_route.dart';

class ImportRoute {
  const ImportRoute._();

  static bool matches(String? routeName) {
    if (routeName == null || routeName.trim().isEmpty) return false;

    final uri = Uri.tryParse(routeName.trim());
    if (uri == null) return false;

    var path = uri.path;
    if (uri.fragment.isNotEmpty && (path.isEmpty || path == '/')) {
      path = uri.fragment;
    }
    if (path.startsWith('#')) path = path.substring(1);
    if (!path.startsWith('/')) path = '/$path';

    return path == '/import';
  }
}

Route<dynamic>? generateAppRoute(
  RouteSettings settings, {
  bool? isWeb,
  NotesService? notesService,
}) {
  if ((isWeb ?? kIsWeb) && ImportRoute.matches(settings.name)) {
    return MaterialPageRoute(
      settings: settings,
      builder: (_) => const ImportPage(),
    );
  }

  return generatePublicNoteRoute(settings, notesService: notesService);
}

/// Builds the pages the app starts with: home, plus the page [initialRoute]
/// names, if any.
///
/// Flutter's default also adds a page for each leading part of the path, so
/// `/note/42` would get a not-found page for `/note` below the note.
List<Route<dynamic>> generateInitialAppRoutes(
  String initialRoute, {
  required WidgetBuilder home,
  bool? isWeb,
}) {
  final linkedRoute = generateAppRoute(
    RouteSettings(name: initialRoute),
    isWeb: isWeb,
  );
  return [
    MaterialPageRoute<dynamic>(
      settings: const RouteSettings(name: Navigator.defaultRouteName),
      builder: home,
    ),
    if (linkedRoute != null) linkedRoute,
  ];
}
