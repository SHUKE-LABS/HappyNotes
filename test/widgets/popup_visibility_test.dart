import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/screens/components/create_note_fab.dart';
import 'package:happy_notes/screens/components/floating_pagination.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:happy_notes/utils/popup_route_observer.dart';
import 'package:happy_notes/widgets/popup_visibility.dart';

Widget _app({
  required PopupRouteObserver observer,
  required Widget home,
}) {
  return MaterialApp(
    theme: HappyTheme.light(),
    navigatorObservers: [observer],
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: home,
  );
}

AnimatedOpacity _visibilityOpacity(WidgetTester tester, Finder owner) {
  return tester.widget<AnimatedOpacity>(
    find.descendant(of: owner, matching: find.byType(AnimatedOpacity)).first,
  );
}

IgnorePointer _visibilityIgnorePointer(WidgetTester tester, Finder owner) {
  return tester.widget<IgnorePointer>(
    find.descendant(of: owner, matching: find.byType(IgnorePointer)).first,
  );
}

void main() {
  testWidgets('popup observer keeps controls hidden across nested popups',
      (tester) async {
    final observer = PopupRouteObserver();
    addTearDown(observer.reset);
    var controlTaps = 0;

    await tester.pumpWidget(
      _app(
        observer: observer,
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                PopupVisibility(
                  observer: observer,
                  child: ElevatedButton(
                    key: const ValueKey<String>('popup-aware-control'),
                    onPressed: () => controlTaps++,
                    child: const Text('Control'),
                  ),
                ),
                ElevatedButton(
                  key: const ValueKey<String>('open-popup'),
                  onPressed: () {
                    showDialog<void>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        content: const Text('First popup'),
                        actions: [
                          TextButton(
                            key: const ValueKey<String>('open-nested-popup'),
                            onPressed: () {
                              showDialog<void>(
                                context: dialogContext,
                                builder: (nestedContext) => AlertDialog(
                                  content: const Text('Nested popup'),
                                  actions: [
                                    TextButton(
                                      key: const ValueKey<String>(
                                        'close-nested-popup',
                                      ),
                                      onPressed: () =>
                                          Navigator.of(nestedContext).pop(),
                                      child: const Text('Close nested'),
                                    ),
                                  ],
                                ),
                              );
                            },
                            child: const Text('Open nested'),
                          ),
                          TextButton(
                            key: const ValueKey<String>('close-popup'),
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            child: const Text('Close'),
                          ),
                        ],
                      ),
                    );
                  },
                  child: const Text('Open popup'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final visibility = find.byType(PopupVisibility);
    expect(_visibilityOpacity(tester, visibility).opacity, 1);
    expect(_visibilityIgnorePointer(tester, visibility).ignoring, isFalse);

    await tester.tap(find.byKey(const ValueKey<String>('open-popup')));
    await tester.pumpAndSettle();
    expect(observer.hasOpenPopup.value, isTrue);
    expect(_visibilityOpacity(tester, visibility).opacity, 0);
    expect(_visibilityIgnorePointer(tester, visibility).ignoring, isTrue);

    await tester.tap(find.byKey(const ValueKey<String>('open-nested-popup')));
    await tester.pumpAndSettle();
    expect(observer.hasOpenPopup.value, isTrue);

    await tester.tap(find.byKey(const ValueKey<String>('close-nested-popup')));
    await tester.pumpAndSettle();
    expect(observer.hasOpenPopup.value, isTrue);

    await tester.tap(find.byKey(const ValueKey<String>('close-popup')));
    await tester.pumpAndSettle();
    expect(observer.hasOpenPopup.value, isFalse);
    expect(_visibilityOpacity(tester, visibility).opacity, 1);
    expect(_visibilityIgnorePointer(tester, visibility).ignoring, isFalse);

    await tester.tap(find.byKey(const ValueKey<String>('popup-aware-control')));
    expect(controlTaps, 1);
  });

  testWidgets('floating pager and FAB hide while its page selector is open',
      (tester) async {
    final observer = PopupRouteObserver();
    addTearDown(observer.reset);
    final selectedPages = <int>[];
    var fabTaps = 0;

    await tester.pumpWidget(
      _app(
        observer: observer,
        home: Scaffold(
          body: SizedBox(
            width: 300,
            height: 500,
            child: FloatingPagination(
              currentPage: 2,
              totalPages: 3,
              navigateToPage: selectedPages.add,
              popupObserver: observer,
            ),
          ),
          floatingActionButton: CreateNoteFAB(
            isPrivate: false,
            heroTag: 'popup-test-fab',
            onPressed: () => fabTaps++,
            popupObserver: observer,
          ),
        ),
      ),
    );

    await tester.longPress(find.text('2'));
    await tester.pumpAndSettle();
    expect(observer.hasOpenPopup.value, isTrue);

    final pager = find.byType(FloatingPagination);
    final fab = find.byType(CreateNoteFAB);
    expect(_visibilityOpacity(tester, pager).opacity, 0);
    expect(_visibilityIgnorePointer(tester, pager).ignoring, isTrue);
    expect(_visibilityOpacity(tester, fab).opacity, 0);
    expect(_visibilityIgnorePointer(tester, fab).ignoring, isTrue);

    await tester.tapAt(const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(observer.hasOpenPopup.value, isFalse);
    expect(_visibilityOpacity(tester, pager).opacity, 1);
    expect(_visibilityOpacity(tester, fab).opacity, 1);
    expect(_visibilityIgnorePointer(tester, pager).ignoring, isFalse);
    expect(_visibilityIgnorePointer(tester, fab).ignoring, isFalse);

    await tester.tap(find.byType(FloatingActionButton));
    expect(fabTaps, 1);

    await tester.longPress(find.text('2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(observer.hasOpenPopup.value, isFalse);
    expect(_visibilityOpacity(tester, pager).opacity, 1);
    expect(_visibilityOpacity(tester, fab).opacity, 1);
    expect(_visibilityIgnorePointer(tester, pager).ignoring, isFalse);
    expect(_visibilityIgnorePointer(tester, fab).ignoring, isFalse);
    await tester.tap(find.byIcon(Icons.arrow_upward));
    expect(selectedPages, <int>[1]);

    await tester.longPress(find.text('2'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(observer.hasOpenPopup.value, isFalse);
    expect(_visibilityOpacity(tester, pager).opacity, 1);
    expect(_visibilityOpacity(tester, fab).opacity, 1);
    expect(_visibilityIgnorePointer(tester, pager).ignoring, isFalse);
    expect(_visibilityIgnorePointer(tester, fab).ignoring, isFalse);
    await tester.tap(find.byType(FloatingActionButton));
    expect(fabTaps, 2);

    await tester.longPress(find.text('2'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '3');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(selectedPages, <int>[1, 3]);
    expect(observer.hasOpenPopup.value, isFalse);
    expect(_visibilityOpacity(tester, pager).opacity, 1);
    expect(_visibilityOpacity(tester, fab).opacity, 1);
    expect(_visibilityIgnorePointer(tester, pager).ignoring, isFalse);
    expect(_visibilityIgnorePointer(tester, fab).ignoring, isFalse);
    await tester.tap(find.byType(FloatingActionButton));
    expect(fabTaps, 3);
  });

  testWidgets('default observer hides a FAB for a plain dialog',
      (tester) async {
    popupRouteObserver.reset();
    addTearDown(popupRouteObserver.reset);
    var fabTaps = 0;

    await tester.pumpWidget(
      _app(
        observer: popupRouteObserver,
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              key: const ValueKey<String>('open-plain-dialog'),
              onPressed: () {
                showDialog<void>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    content: const Text('Plain dialog'),
                    actions: [
                      TextButton(
                        key: const ValueKey<String>('close-plain-dialog'),
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                );
              },
              child: const Text('Open dialog'),
            ),
            floatingActionButton: CreateNoteFAB(
              isPrivate: false,
              heroTag: 'default-observer-fab',
              onPressed: () => fabTaps++,
            ),
          ),
        ),
      ),
    );

    final fab = find.byType(CreateNoteFAB);
    expect(_visibilityOpacity(tester, fab).opacity, 1);

    await tester.tap(find.byKey(const ValueKey<String>('open-plain-dialog')));
    await tester.pumpAndSettle();
    expect(popupRouteObserver.hasOpenPopup.value, isTrue);
    expect(_visibilityOpacity(tester, fab).opacity, 0);
    expect(_visibilityIgnorePointer(tester, fab).ignoring, isTrue);

    await tester.tap(find.byKey(const ValueKey<String>('close-plain-dialog')));
    await tester.pumpAndSettle();
    expect(popupRouteObserver.hasOpenPopup.value, isFalse);
    expect(_visibilityOpacity(tester, fab).opacity, 1);
    expect(_visibilityIgnorePointer(tester, fab).ignoring, isFalse);
    await tester.tap(find.byType(FloatingActionButton));
    expect(fabTaps, 1);
  });
}
