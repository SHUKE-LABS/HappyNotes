import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';

import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/providers/locale_provider.dart';
import 'package:happy_notes/screens/components/note_list/note_list.dart';
import 'package:happy_notes/screens/components/note_list/note_list_item.dart';
import 'package:happy_notes/screens/settings/settings.dart';
import 'package:happy_notes/entities/user.dart';
import '../test_helpers/seq_logger_setup.dart';

Widget _localizedApp(Widget child) {
  return MaterialApp(
    locale: const Locale('zh'),
    supportedLocales: LocaleProvider.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: child,
  );
}

Note _note() {
  return Note(
    id: 1,
    userId: 1,
    content: '测试笔记',
    isPrivate: true,
    isMarkdown: false,
    isLong: false,
    createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
    user: User(
      username: 'testuser',
      email: 'test@example.com',
      gravatar: '',
      createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
    ),
    tags: const [],
  );
}

void main() {
  setUpAll(setupSeqLoggerForTesting);

  test('LocaleProvider persists a manual language and can reset it', () async {
    SharedPreferences.setMockInitialValues({});
    final provider = LocaleProvider();

    await provider.initialize();
    await provider.changeLocale(const Locale('zh'));
    expect(provider.locale, const Locale('zh'));
    expect(provider.isAutoDetectMode, isFalse);

    final restored = LocaleProvider();
    await restored.initialize();
    expect(restored.locale, const Locale('zh'));
    expect(restored.isAutoDetectMode, isFalse);

    await restored.resetToSystemLocale();
    expect(restored.isAutoDetectMode, isTrue);
  });

  testWidgets('Settings renders Chinese UI under zh', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await GetIt.instance.reset();
    di.init();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
          ChangeNotifierProvider<LocaleProvider>(
            create: (_) => LocaleProvider(),
          ),
        ],
        child: _localizedApp(const Settings()),
      ),
    );
    await tester.pump();

    expect(find.text('设置'), findsOneWidget);
    expect(find.text('每页数量'), findsOneWidget);
    expect(find.text('Settings'), findsNothing);
  });

  testWidgets('note-list actions use Chinese UI labels under zh', (tester) async {
    await tester.pumpWidget(
      _localizedApp(
        Scaffold(
          body: NoteListItem(
            note: _note(),
            callbacks: ListItemCallbacks<Note>(onDelete: (_) {}),
            config: const ListItemConfig(enableDismiss: true),
          ),
        ),
      ),
    );
    await tester.pump();
    unawaited(
      Slidable.of(
        tester.element(
          find.byKey(const ValueKey<String>('e2e-note-list-item-1')),
        ),
      )!
          .openEndActionPane(),
    );
    await tester.pumpAndSettle();

    expect(find.text('公开'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    expect(find.text('Public'), findsNothing);
  });
}
