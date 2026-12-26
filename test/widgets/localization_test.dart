import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

Widget _localizedApp(Widget child, {Locale locale = const Locale('zh')}) {
  return MaterialApp(
    locale: locale,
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

List<String> _englishTemplates() {
  final english = jsonDecode(
    File('lib/l10n/app_en.arb').readAsStringSync(),
  ) as Map<String, dynamic>;
  final chinese = jsonDecode(
    File('lib/l10n/app_zh.arb').readAsStringSync(),
  ) as Map<String, dynamic>;

  return english.entries
      .where((entry) => !entry.key.startsWith('@'))
      .where((entry) => entry.value is String)
      .where((entry) => entry.value != chinese[entry.key])
      // Raw templates cannot be rendered literally by the generated getters.
      .where((entry) => !entry.value.toString().contains('{'))
      .map((entry) => entry.value as String)
      .toList(growable: false);
}

void _expectNoEnglishTemplates(
  WidgetTester tester,
  List<String> templates,
) {
  final renderedText = tester
      .widgetList<Text>(find.byType(Text, skipOffstage: false))
      .map((widget) => widget.data ?? widget.textSpan?.toPlainText() ?? '')
      .toSet();

  for (final template in templates) {
    expect(
      renderedText,
      isNot(contains(template)),
      reason: 'Untranslated English template rendered: $template',
    );
  }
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

  testWidgets(
      'LocaleProvider matches the system language and falls back to English',
      (tester) async {
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    tester.platformDispatcher.localesTestValue = [
      const Locale('zh', 'CN'),
    ];
    SharedPreferences.setMockInitialValues({});
    final chineseProvider = LocaleProvider();
    await chineseProvider.initialize();
    expect(chineseProvider.locale, const Locale('zh'));
    expect(chineseProvider.isAutoDetectMode, isTrue);

    await chineseProvider.changeLocale(const Locale('en'));
    await chineseProvider.resetToSystemLocale();
    expect(chineseProvider.locale, const Locale('zh'));
    expect(chineseProvider.isAutoDetectMode, isTrue);

    tester.platformDispatcher.localesTestValue = [const Locale('fr')];
    SharedPreferences.setMockInitialValues({});
    final fallbackProvider = LocaleProvider();
    await fallbackProvider.initialize();
    expect(fallbackProvider.locale, const Locale('en'));
    expect(fallbackProvider.isAutoDetectMode, isTrue);

    await fallbackProvider.changeLocale(const Locale('zh'));
    await fallbackProvider.resetToSystemLocale();
    expect(fallbackProvider.locale, const Locale('en'));
    expect(fallbackProvider.isAutoDetectMode, isTrue);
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
    final templates = _englishTemplates();
    _expectNoEnglishTemplates(tester, templates);
  });

  testWidgets('Settings subtitles omit terminal punctuation in both locales',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(800, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const expectedSubtitles = <String, List<String>>{
      'en': [
        'Number of notes per page',
        'New notes use Markdown by default',
        'New notes are private by default',
        'Set up Telegram sync',
        'Set up Mastodon sync',
        'Set up Fanfou sync',
        'Set up Ember sync (public notes only)',
        'Bring your past Fanfou or Mastodon posts into Happy Notes',
        'Permanently delete your account and notes',
        'Get help and support',
      ],
      'zh': [
        '每页显示的笔记数量',
        '新笔记默认启用 Markdown 支持',
        '新笔记默认设为私密',
        '设置 Telegram 同步',
        '设置 Mastodon 同步',
        '设置饭否同步',
        '设置 Ember 同步（仅公开笔记）',
        '将你过去发布在饭否或 Mastodon 上的内容导入快乐笔记',
        '永久删除你的账号和笔记',
        '获取帮助和支持',
      ],
    };

    for (final locale in const [Locale('en'), Locale('zh')]) {
      await GetIt.instance.reset();
      di.init();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(
              create: (_) => AuthProvider(),
            ),
            ChangeNotifierProvider<LocaleProvider>(
              create: (_) => LocaleProvider(),
            ),
          ],
          child: _localizedApp(const Settings(), locale: locale),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(locale.languageCode == 'en' ? 'Private by default' : '默认私密'),
        findsOneWidget,
      );
      expect(find.text('Markdown'), findsOneWidget);

      final subtitles = tester
          .widgetList<ListTile>(
            find.byType(ListTile, skipOffstage: false),
          )
          .map((tile) => tile.subtitle)
          .whereType<Text>()
          .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
          .toList(growable: false);

      expect(subtitles.length, greaterThanOrEqualTo(10));
      expect(
        subtitles,
        containsAll(expectedSubtitles[locale.languageCode]!),
      );
      for (final subtitle in subtitles) {
        expect(
          subtitle,
          isNot(anyOf(endsWith('.'), endsWith('。'))),
          reason: 'Settings subtitle has terminal punctuation: $subtitle',
        );
      }
    }
  });

  testWidgets('note-list actions use Chinese UI labels under zh',
      (tester) async {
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
    _expectNoEnglishTemplates(tester, _englishTemplates());
  });

  testWidgets(
      'Settings language selector changes and persists the app language',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await GetIt.instance.reset();
    di.init();

    final localeProvider = LocaleProvider();
    await localeProvider.changeLocale(const Locale('en'));

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
          ChangeNotifierProvider<LocaleProvider>.value(value: localeProvider),
        ],
        child: Consumer<LocaleProvider>(
          builder: (context, provider, child) =>
              _localizedApp(const Settings(), locale: provider.locale),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final languageDropdown = find.byWidgetPredicate(
      (widget) => widget is DropdownButton<Locale>,
    );
    expect(languageDropdown, findsOneWidget);

    await tester.tap(languageDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('简体中文'));
    await tester.pumpAndSettle();

    expect(localeProvider.locale, const Locale('zh'));
    expect(localeProvider.isAutoDetectMode, isFalse);
    expect(
        (await SharedPreferences.getInstance()).getString('app_locale'), 'zh');
    expect(find.text('设置'), findsOneWidget);

    await tester.tap(languageDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('跟随系统').last);
    await tester.pumpAndSettle();

    expect(localeProvider.isAutoDetectMode, isTrue);
    expect(
        (await SharedPreferences.getInstance())
            .getBool('app_locale_auto_detect'),
        isTrue);
  });
}
