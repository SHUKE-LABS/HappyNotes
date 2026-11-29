import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/utils/calendar_date.dart';

void expectDate(DateTime actual, int year, int month, int day) {
  expect(actual.year, year);
  expect(actual.month, month);
  expect(actual.day, day);
}

void main() {
  test('steps forward across the Pacific/Auckland autumn DST transition', () {
    final aprilFourth = DateTime(2026, 4, 4);

    final aprilFifth = addCalendarDays(aprilFourth, 1);
    final aprilSixth = addCalendarDays(aprilFifth, 1);

    expectDate(aprilFifth, 2026, 4, 5);
    expectDate(aprilSixth, 2026, 4, 6);
  });

  test('steps backward across the Pacific/Auckland spring DST transition', () {
    final septemberTwentyEighth = DateTime(2026, 9, 28);

    final septemberTwentySeventh = addCalendarDays(septemberTwentyEighth, -1);
    final septemberTwentySixth = addCalendarDays(septemberTwentySeventh, -1);

    expectDate(septemberTwentySeventh, 2026, 9, 27);
    expectDate(septemberTwentySixth, 2026, 9, 26);
  });

  test('normalizes month and year boundaries', () {
    expectDate(addCalendarDays(DateTime(2026, 12, 31), 1), 2027, 1, 1);
    expectDate(addCalendarDays(DateTime(2026, 3, 1), -1), 2026, 2, 28);
  });
}
