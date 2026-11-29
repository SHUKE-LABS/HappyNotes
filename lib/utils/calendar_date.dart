/// Returns [date] shifted by [days] calendar days at local midnight.
///
/// Constructing the result from calendar components avoids treating a day as
/// a fixed 24-hour duration across daylight-saving transitions.
DateTime addCalendarDays(DateTime date, int days) {
  return DateTime(date.year, date.month, date.day + days);
}
