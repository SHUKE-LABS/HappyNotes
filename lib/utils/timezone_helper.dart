import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../services/seq_logger.dart';

class TimezoneHelper {
  static const String assetPath = 'packages/timezone/data/latest.tzf';

  static bool _isInitialized = false;
  static Future<void>? _initialization;
  static final ValueNotifier<bool> _readiness = ValueNotifier<bool>(false);
  static final Map<String, tz.Location?> _locations = {};

  static ValueListenable<bool> get readiness => _readiness;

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

  /// Initializes the IANA timezone database from the application asset once.
  ///
  /// Callers can safely share the returned future while a load is in flight.
  /// Until the asset is ready, timezone formatting deliberately falls back to
  /// device-local time.
  static Future<void> initialize({AssetBundle? assetBundle}) {
    if (_isInitialized) return Future<void>.value();
    return _initialization ??= _loadDatabase(assetBundle ?? rootBundle);
  }

  static Future<void> _loadDatabase(AssetBundle assetBundle) async {
    try {
      final data = await assetBundle.load(assetPath);
      tz.initializeDatabase(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      _locations.clear();
      _isInitialized = true;
      _readiness.value = true;
    } catch (error, stackTrace) {
      _logInitializationFailure(error, stackTrace);
    } finally {
      _initialization = null;
    }
  }

  static void _logInitializationFailure(Object error, StackTrace stackTrace) {
    try {
      SeqLogger.severe(
          'Failed to load timezone database asset', error, stackTrace);
    } catch (_) {
      debugPrint('Failed to load timezone database asset: $error');
    }
  }

  @visibleForTesting
  static void resetForTesting() {
    _initialization = null;
    _isInitialized = false;
    _locations.clear();
    _readiness.value = false;
    tz.timeZoneDatabase.clear();
  }

  static tz.Location? _locationFor(String timezone) {
    // A lookup before the asset is loaded is a normal first-frame fallback,
    // not an unknown timezone. Do not poison the cache with a null entry.
    if (!_isInitialized) return null;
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
