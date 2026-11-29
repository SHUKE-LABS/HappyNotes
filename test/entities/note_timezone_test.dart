import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/entities/user_settings.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/list_grouper.dart';
import 'package:happy_notes/utils/timezone_helper.dart';

Note _note(int createdAt) {
  return Note(
    id: 1,
    userId: 1,
    content: 'memory',
    isPrivate: false,
    isLong: false,
    isMarkdown: false,
    createdAt: createdAt,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await TimezoneHelper.initialize();
    UserSession().userSettings = [
      UserSettings(
        id: 1,
        userId: 1,
        settingName: AppConstants.timezone,
        settingValue: 'Pacific/Auckland',
      ),
    ];
  });

  tearDown(() {
    UserSession().userSettings = null;
  });

  test('uses NZDT for a note near the start of the configured day', () {
    // 1999-11-28 11:30Z is 1999-11-29 00:30 NZDT, not the device date.
    final note = _note(943788600);

    expect(note.createdDate, '1999-11-29');
    expect(note.createdTime, '00:30');

    // 1999-11-28 13:00Z is the issue's reported 1999-11-29 02:00 NZDT case.
    expect(_note(943794000).createdDate, '1999-11-29');
    expect(_note(943794000).createdTime, '02:00');
  });

  test('uses NZST outside daylight saving time', () {
    // 1999-07-04 12:30Z is 1999-07-05 00:30 NZST (+12).
    final note = _note(931091400);

    expect(note.createdDate, '1999-07-05');
    expect(note.createdTime, '00:30');
  });

  test('formats the historical Auckland note at the configured local time', () {
    final createdAt =
        DateTime.utc(1999, 11, 28, 18).millisecondsSinceEpoch ~/ 1000;
    final note = _note(createdAt);

    expect(note.createdDate, '1999-11-29');
    expect(note.createdTime, '07:00');
  });

  test('grouping keys use the configured timezone', () {
    final grouped = ListGrouper.groupByDate(
      [_note(943788600)],
      (note) => note.createdDate,
    );

    expect(grouped.keys, contains('1999-11-29'));
  });

  test('unknown timezone IDs fall back to device-local formatting', () {
    final dateTime = DateTime.fromMillisecondsSinceEpoch(943788600 * 1000);
    final expected = DateFormat('yyyy-MM-dd HH:mm').format(dateTime.toLocal());

    expect(
      TimezoneHelper.formatDateTime(
        dateTime,
        'Unknown/Timezone',
        'yyyy-MM-dd HH:mm',
      ),
      expected,
    );
  });
}
