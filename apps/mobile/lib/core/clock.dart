/// The current local time. Injected so search defaults and date limits can be
/// tested with a fixed day.
typedef Clock = DateTime Function();

DateTime systemClock() => DateTime.now();

/// The calendar day of [time], without the time of day.
DateTime calendarDay(DateTime time) =>
    DateTime(time.year, time.month, time.day);

/// [days] calendar days after [day], safe across daylight-saving changes.
DateTime addDays(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);

/// [date] as the API's `YYYY-MM-DD` local calendar date.
String calendarDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
