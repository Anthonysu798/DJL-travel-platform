/// Traveler-facing dates, times and zones, shared by every screen so the app
/// reads the same way as the web site: human dates ("Sat, Feb 6, 2027"),
/// 24-hour times ("10:00"), and zones as places ("Toronto time"), never an
/// ISO date, an IANA id or "(UTC)".
library;

import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Sat, Feb 6, 2027" for the calendar day of [date] (its own fields, no
/// zone conversion).
String humanDay(DateTime date) {
  // The weekday of the calendar day itself, independent of the device zone.
  final day = DateTime.utc(date.year, date.month, date.day);
  return '${_weekdays[day.weekday - 1]}, ${_months[day.month - 1]} ${day.day}, ${day.year}';
}

/// "Sat, Feb 6, 2027" for an API calendar date (`YYYY-MM-DD`, or the date
/// part of a local timestamp). Text that is not a date is returned as sent.
String humanDate(String input) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(input);
  if (match == null) return input;
  final (year, month, day) = (
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
  if (month < 1 || month > 12 || day < 1 || day > 31) return input;
  return humanDay(DateTime.utc(year, month, day));
}

String _clock(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

/// An API wall time (`YYYY-MM-DDTHH:MM…`, optionally with its UTC offset) as
/// "Sat, Feb 6, 2027 · 10:00" in its own place. The offset is not shown: the
/// screen names the place ("Toronto time") instead.
///
/// An absolute UTC instant (ending in `Z`) has no place of its own, so it is
/// shown in the device's zone by [instantTime].
String formatLocalTime(String input) {
  if (input.endsWith('Z') || input.endsWith('z')) return instantTime(input);
  final match = RegExp(
    r'^(\d{4}-\d{2}-\d{2})(?:T(\d{2}):(\d{2}))?',
  ).firstMatch(input);
  if (match == null) return input;
  final date = humanDate(match.group(1)!);
  if (match.group(2) == null) return date;
  return '$date · ${match.group(2)}:${match.group(3)}';
}

/// An absolute instant (a quote or cancellation expiry) as
/// "Mon, Dec 7, 2026 · 11:28" in the traveler's own device zone, with no zone
/// label. Text that is not an instant is returned as sent.
String instantTime(String instant) {
  final parsed = DateTime.tryParse(instant);
  if (parsed == null) return instant;
  final local = parsed.toLocal();
  return '${humanDay(local)} · ${_clock(local.hour, local.minute)}';
}

/// "Toronto time" for `America/Toronto`, "Buenos Aires time" for
/// `America/Argentina/Buenos_Aires`: the place, never the IANA id. A missing
/// or unnamed zone reads "local time", and so do the `Etc/` zones
/// ("Etc/UTC", "Etc/GMT+5", whose sign is the reverse of the UTC offset),
/// which name no place.
String zonePlace(String? zone) {
  if (zone == null || !zone.contains('/') || zone.startsWith('Etc/')) {
    return 'local time';
  }
  final place = zone.substring(zone.lastIndexOf('/') + 1).replaceAll('_', ' ');
  return place.isEmpty ? 'local time' : '$place time';
}

bool _zonesLoaded = false;

/// The IANA zone [name] from the bundled time zone database, or null when it
/// is missing or unknown to this build.
tz.Location? _zone(String? name) {
  if (name == null || name.isEmpty) return null;
  if (!_zonesLoaded) {
    tz_data.initializeTimeZones();
    _zonesLoaded = true;
  }
  try {
    return tz.getLocation(name);
  } on Object {
    return null;
  }
}

/// An absolute instant (such as a quote expiry) worded like a deadline, in
/// the wall time of [zone], the offer's or trip's own zone:
/// "Thu, Jan 7, 2027 · 10:15 (Toronto time)". A zone that names no place
/// (an `Etc/` zone) shows its own wall time as "(local time)". Without a
/// zone, or with one this build does not know, the instant is shown in the
/// device's zone, also as "(local time)": never an IANA id or "(UTC)". Text
/// that is not an instant is returned as sent.
String zonedInstantTime(String instant, String? zone) {
  final parsed = DateTime.tryParse(instant);
  if (parsed == null) return instant;
  final location = _zone(zone);
  if (location == null) return '${instantTime(instant)} (local time)';
  final wall = tz.TZDateTime.from(parsed, location);
  final day = DateTime.utc(wall.year, wall.month, wall.day);
  return '${humanDay(day)} · ${_clock(wall.hour, wall.minute)} (${zonePlace(zone)})';
}

// Additions for the "Ticket and Ledger" screens (docs/design/mobile.md). The
// functions above and their output are unchanged.

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

DateTime _calendarDay(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

/// "Fri, Jan 8" for the calendar day of [date], without the year (ticket
/// anchors and ranges within one search).
String shortDay(DateTime date) {
  final day = _calendarDay(date);
  return '${_weekdays[day.weekday - 1]}, ${_months[day.month - 1]} ${day.day}';
}

/// "Friday, January 8, 2027": a calendar day as a screen reader should say
/// it (calendar day cells).
String spokenDay(DateTime date) {
  final day = _calendarDay(date);
  return '${_weekdayNames[day.weekday - 1]}, ${_monthNames[day.month - 1]} ${day.day}, ${day.year}';
}

/// "January 2027": a calendar month heading.
String monthTitle(DateTime date) =>
    '${_monthNames[date.month - 1]} ${date.year}';

/// "Fri, Jan 8 – Sun, Jan 10": a stay or rental between two calendar days,
/// with the year on both ends only when they fall in different years.
String dayRange(DateTime start, DateTime end) {
  if (start.year != end.year) return '${humanDay(start)} – ${humanDay(end)}';
  return '${shortDay(start)} – ${shortDay(end)}';
}

/// "Jan 8 – 10" within one month, "Jan 31 – Feb 2" across months: the
/// compact range on the price stub and trip stubs.
String compactRange(DateTime start, DateTime end) {
  final from = _calendarDay(start);
  final to = _calendarDay(end);
  final head = '${_months[from.month - 1]} ${from.day}';
  if (from.year == to.year && from.month == to.month) {
    return from.day == to.day ? head : '$head – ${to.day}';
  }
  return '$head – ${_months[to.month - 1]} ${to.day}';
}

/// "Updated 09:41": when a refreshed list or receipt was last read, in the
/// device's own 24-hour time.
String updatedAt(DateTime time) {
  final local = time.toLocal();
  return 'Updated ${_clock(local.hour, local.minute)}';
}

/// "4 h 55 min", "45 min", "2 h": a flight or layover duration.
String durationText(int minutes) {
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (hours == 0) return '$rest min';
  if (rest == 0) return '$hours h';
  return '$hours h $rest min';
}
