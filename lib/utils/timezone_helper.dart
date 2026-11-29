import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class TimezoneHelper {
  static bool _isInitialized = false;
  static final Map<String, tz.Location?> _locations = {};

  // List of timezones with their names and UTC offsets
  static const List<Map<String, String>> timezones = [
    {'name': 'UTC', 'offset': '+00:00'},
    {'name': 'Pacific/Midway', 'offset': '-11:00'},
    {'name': 'Pacific/Honolulu', 'offset': '-10:00'},
    {'name': 'America/Anchorage', 'offset': '-09:00'},
    {'name': 'America/Los_Angeles', 'offset': '-08:00'},
    {'name': 'America/Denver', 'offset': '-07:00'},
    {'name': 'America/Chicago', 'offset': '-06:00'},
    {'name': 'America/New_York', 'offset': '-05:00'},
    {'name': 'America/Caracas', 'offset': '-04:30'},
    {'name': 'America/Santiago', 'offset': '-04:00'},
    {'name': 'America/St_Johns', 'offset': '-03:30'},
    {'name': 'America/Bahia', 'offset': '-03:00'},
    {'name': 'Atlantic/Azores', 'offset': '-01:00'},
    {'name': 'Europe/London', 'offset': '+00:00'},
    {'name': 'Europe/Berlin', 'offset': '+01:00'},
    {'name': 'Africa/Cairo', 'offset': '+02:00'},
    {'name': 'Asia/Jerusalem', 'offset': '+02:00'},
    {'name': 'Asia/Baghdad', 'offset': '+03:00'},
    {'name': 'Asia/Tehran', 'offset': '+03:30'},
    {'name': 'Asia/Dubai', 'offset': '+04:00'},
    {'name': 'Asia/Kabul', 'offset': '+04:30'},
    {'name': 'Asia/Karachi', 'offset': '+05:00'},
    {'name': 'Asia/Kolkata', 'offset': '+05:30'},
    {'name': 'Asia/Kathmandu', 'offset': '+05:45'},
    {'name': 'Asia/Dhaka', 'offset': '+06:00'},
    {'name': 'Asia/Yangon', 'offset': '+06:30'},
    {'name': 'Asia/Bangkok', 'offset': '+07:00'},
    {'name': 'Asia/Shanghai', 'offset': '+08:00'},
    {'name': 'Asia/Tokyo', 'offset': '+09:00'},
    {'name': 'Australia/Darwin', 'offset': '+09:30'},
    {'name': 'Australia/Sydney', 'offset': '+10:00'},
    {'name': 'Pacific/Guam', 'offset': '+10:00'},
    {'name': 'Pacific/Noumea', 'offset': '+11:00'},
    {'name': 'Pacific/Auckland', 'offset': '+12:00'},
    {'name': 'Pacific/Fiji', 'offset': '+12:00'},
    {'name': 'Pacific/Chatham', 'offset': '+12:45'},
    {'name': 'Pacific/Tongatapu', 'offset': '+13:00'},
    {'name': 'Pacific/Kiritimati', 'offset': '+14:00'},
  ];

  /// Initializes the bundled IANA timezone database once.
  static void initialize() {
    if (_isInitialized) return;
    tz_data.initializeTimeZones();
    _isInitialized = true;
  }

  static tz.Location? _locationFor(String timezone) {
    initialize();
    if (_locations.containsKey(timezone)) return _locations[timezone];

    try {
      final location = tz.getLocation(timezone);
      _locations[timezone] = location;
      return location;
    } catch (_) {
      // Settings can outlive the list of selectable zones. Preserve the
      // device-local behavior instead of silently changing the calendar day
      // to UTC when an unknown ID is encountered.
      _locations[timezone] = null;
      return null;
    }
  }

  /// Converts [dateTime] to an IANA timezone, falling back to device-local
  /// time when [timezone] is not recognized.
  static DateTime toTimezone(DateTime dateTime, String timezone) {
    final location = _locationFor(timezone);
    if (location == null) return dateTime.toLocal();
    return tz.TZDateTime.from(dateTime.toUtc(), location);
  }

  /// Formats the given DateTime in an IANA timezone.
  static String formatDateTime(
    DateTime dateTime,
    String timezone, [
    String format = 'yyyy-MM-dd HH:mm:ss',
  ]) {
    final dateTimeInTimezone = toTimezone(dateTime, timezone);
    return DateFormat(format).format(dateTimeInTimezone);
  }
}
