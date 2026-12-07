import 'package:intl/intl.dart';

enum UserDateFormat {
  dateHeader,
  memoriesDayHeader,
  newNoteDate,
}

class DateFormatHelper {
  const DateFormatHelper._();

  static String format(
    DateTime date,
    String locale,
    UserDateFormat format,
  ) {
    if (locale.startsWith('zh')) {
      final pattern =
          format == UserDateFormat.newNoteDate ? 'y年M月d日' : 'y年M月d日 EEEE';
      return DateFormat(pattern, locale).format(date);
    }

    return switch (format) {
      UserDateFormat.dateHeader =>
        DateFormat('EEEE, MMM d, yyyy', locale).format(date),
      UserDateFormat.memoriesDayHeader =>
        DateFormat.yMMMEd(locale).format(date),
      UserDateFormat.newNoteDate =>
        DateFormat('dd-MMM-yyyy', locale).format(date),
    };
  }
}
