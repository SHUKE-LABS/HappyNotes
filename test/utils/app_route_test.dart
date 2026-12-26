import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/utils/app_route.dart';

void main() {
  test('matches direct and hash import paths', () {
    expect(ImportRoute.matches('/import'), isTrue);
    expect(ImportRoute.matches('https://happynotes.example/#/import'), isTrue);
    expect(ImportRoute.matches('/import/extra'), isFalse);
  });

  test('registers import only for web routes', () {
    final webRoute = generateAppRoute(
      const RouteSettings(name: '/import'),
      isWeb: true,
    );
    final nativeRoute = generateAppRoute(
      const RouteSettings(name: '/import'),
      isWeb: false,
    );

    expect(webRoute, isA<MaterialPageRoute<dynamic>>());
    expect(nativeRoute, isNull);
  });

  test('keeps public note routing available on every platform', () {
    final route = generateAppRoute(
      const RouteSettings(name: '/note/42'),
      isWeb: false,
    );

    expect(route, isA<MaterialPageRoute<dynamic>>());
  });

  group('generateInitialAppRoutes', () {
    List<String?> startRoutes(String initialRoute, {required bool isWeb}) => [
          for (final route in generateInitialAppRoutes(
            initialRoute,
            home: (_) => const SizedBox(),
            isWeb: isWeb,
          ))
            route.settings.name,
        ];

    test('puts only home below the linked page', () {
      expect(startRoutes('/note/42', isWeb: true), ['/', '/note/42']);
      expect(startRoutes('/note', isWeb: true), ['/', '/note']);
      expect(startRoutes('/import', isWeb: true), ['/', '/import']);
    });

    test('opens home only when no page is linked', () {
      expect(startRoutes('/', isWeb: true), ['/']);
      expect(startRoutes('/unknown', isWeb: true), ['/']);
      expect(startRoutes('/import', isWeb: false), ['/']);
    });
  });
}
