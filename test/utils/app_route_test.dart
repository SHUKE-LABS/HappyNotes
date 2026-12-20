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
}
