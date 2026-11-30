import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/note_list/note_list.dart';
import 'package:happy_notes/screens/components/note_list/note_list_item.dart';
import 'package:happy_notes/entities/user_settings.dart';
import 'package:happy_notes/utils/timezone_helper.dart';

class _DeferredAssetBundle extends CachingAssetBundle {
  final Future<ByteData> _data;

  _DeferredAssetBundle(this._data);

  @override
  Future<ByteData> load(String key) => _data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('date text updates when the timezone asset becomes ready',
      (tester) async {
    TimezoneHelper.resetForTesting();
    UserSession().userSettings = [
      UserSettings(
        id: 1,
        userId: 1,
        settingName: AppConstants.timezone,
        settingValue: 'Pacific/Kiritimati',
      ),
    ];
    addTearDown(() {
      UserSession().userSettings = null;
      TimezoneHelper.resetForTesting();
    });

    final deferredData = Completer<ByteData>();
    final initialization = TimezoneHelper.initialize(
      assetBundle: _DeferredAssetBundle(deferredData.future),
    );
    final note = Note(
      id: 1,
      userId: 1,
      content: 'historical note',
      isPrivate: false,
      isLong: false,
      isMarkdown: false,
      createdAt: DateTime.utc(1999, 11, 28, 18).millisecondsSinceEpoch ~/ 1000,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: NoteListItem(
          note: note,
          callbacks: const ListItemCallbacks<Note>(),
          config: const ListItemConfig(showDate: true),
        ),
      ),
    );
    await tester.pump();

    expect(TimezoneHelper.readiness.value, isFalse);
    final localDate = TimezoneHelper.formatDateTime(
      DateTime.fromMillisecondsSinceEpoch(note.createdAt * 1000),
      'Pacific/Kiritimati',
      'yyyy-MM-dd HH:mm',
    );
    const configuredDate = '1999-11-29 08:00';
    expect(localDate, isNot(configuredDate));
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Text && widget.data?.contains(localDate) == true,
      ),
      findsOneWidget,
    );

    deferredData.complete(await rootBundle.load(TimezoneHelper.assetPath));
    await initialization;
    await tester.pump();

    expect(TimezoneHelper.readiness.value, isTrue);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text && widget.data?.contains(configuredDate) == true,
      ),
      findsOneWidget,
    );
  });
}
