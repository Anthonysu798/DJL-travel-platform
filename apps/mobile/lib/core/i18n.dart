import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

final languageNames = {
  const Locale('en'): 'English',
  const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'): '简体中文',
  const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'): '繁體中文',
  const Locale('fr'): 'Français',
  const Locale('es'): 'Español',
};
const delegates = <LocalizationsDelegate<dynamic>>[
  _CopyDelegate(),
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];
final languagePreference = ValueNotifier<Locale?>(null);
const _key = 'djl.language';

/// A host may supply its own locale notifier. Changes stay local to this
/// instance unless the host explicitly shares the notifier.
class TravelLanguage extends InheritedWidget {
  const TravelLanguage({
    required this.preference,
    required super.child,
    super.key,
  });
  final ValueNotifier<Locale?> preference;
  @override
  bool updateShouldNotify(TravelLanguage oldWidget) =>
      preference != oldWidget.preference;
}

Future<void> saveTravelLanguage(BuildContext context, Locale locale) async {
  final scope = context.getInheritedWidgetOfExactType<TravelLanguage>();
  if (scope == null) return saveLanguage(locale);
  scope.preference.value = locale;
}

/// Applies [locale] at once and keeps it for the next launch.
Future<void> saveLanguage(Locale locale) async {
  languagePreference.value = locale;
  try {
    await SharedPreferencesAsync().setString(_key, locale.toLanguageTag());
  } on PlatformException {
    /* The in-memory preference remains active. */
  }
}

Future<void> restoreLanguage() async {
  try {
    final saved = await SharedPreferencesAsync().getString(_key);
    languagePreference.value = languageNames.keys
        .where((l) => l.toLanguageTag() == saved)
        .firstOrNull;
  } on PlatformException {
    /* Use the device language if preferences are unavailable. */
  }
}

Locale resolveLanguage(List<Locale>? devices, Iterable<Locale> supported) {
  for (final d in devices ?? const <Locale>[]) {
    if (d.languageCode == 'zh') {
      final traditional =
          d.scriptCode == 'Hant' ||
          (d.scriptCode == null &&
              const ['HK', 'TW', 'MO'].contains(d.countryCode));
      return Locale.fromSubtags(
        languageCode: 'zh',
        scriptCode: traditional ? 'Hant' : 'Hans',
      );
    }
    if (languageNames.containsKey(Locale(d.languageCode))) {
      return Locale(d.languageCode);
    }
  }
  return const Locale('en');
}

class _CopyDelegate extends LocalizationsDelegate<TravelCopy> {
  const _CopyDelegate();
  @override
  bool isSupported(Locale locale) => languageNames.containsKey(locale);
  static final _loaded = <Locale, TravelCopy>{};
  @override
  Future<TravelCopy> load(Locale locale) {
    final found = _loaded[locale];
    if (found != null) return SynchronousFuture(found);
    if (locale.languageCode == 'en') {
      return SynchronousFuture(TravelCopy(locale, {}));
    }
    return rootBundle
        .loadString(
          'packages/djl_languages/messages/${locale.toLanguageTag()}.json',
        )
        .then(
          (s) => _loaded[locale] = TravelCopy(
            locale,
            Map<String, String>.from(jsonDecode(s) as Map),
          ),
        );
  }

  @override
  bool shouldReload(_CopyDelegate old) => false;
}

// Translate presentation strings only. Form values, server codes and request data stay unchanged.
T trCopy<T>(BuildContext context, T source) {
  if (source is! String || source.isEmpty) return source;
  final copy = Localizations.of<TravelCopy>(context, TravelCopy);
  if (copy == null || copy.locale.languageCode == 'en') return source;
  return copy.text(source) as T;
}

class TravelCopy {
  TravelCopy(this.locale, this.messages);
  final Locale locale;
  final Map<String, String> messages;
  String get tag => locale.languageCode == 'zh'
      ? (locale.scriptCode == 'Hant' ? 'zh_TW' : 'zh_CN')
      : locale.languageCode;
  static final _number = RegExp(r'\b\d+\b');
  static final _slot = RegExp(r'\{(\d+)\}');
  // Match only complete, canonical en-CA amounts. A localized decimal comma
  // is never a grouping mark. In particular a second pass (e.g. KeptText
  // inside a fare or receipt) must leave "USD 75,00" and "USD 1.250,00" alone.
  static final _money = RegExp(
    r'\b(USD|CAD|EUR|GBP|JPY|CNY|HKD|AUD|CHF|KRW|SGD|MXN|NZD) '
    r'(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d{2}))?\b(?![,.]\d|[ \u202f]\d{3}\b)',
  );
  late final _decimal = NumberFormat.decimalPattern(tag);
  String _formatPrice(Match match) {
    final units = int.tryParse(match[2]!.replaceAll(',', ''));
    if (units == null) return match[0]!;
    final fraction = match[3];
    final whole = _decimal.format(units);
    final suffix = fraction == null
        ? ''
        : _decimal.symbols.DECIMAL_SEP + fraction;
    return '${match[1]} $whole$suffix';
  }

  // Interpolate each argument once. A translated value, especially an
  // amount or a time, must never be interpreted as part of the template.
  String _message(String key, List<String> values) =>
      (messages[key] ?? key).replaceAllMapped(
        _slot,
        (m) => values.elementAtOrNull(int.parse(m[1]!)) ?? m[0]!,
      );

  static final _zone = RegExp(r'\(([A-Za-zÀ-ÿ -]+) time\)');
  static final _timeLabel = RegExp(r'^(Depart|Updated) (\d{2}:\d{2})$');
  static final _airportRoute = RegExp(
    r'^(Flights from |Route from )?([A-Z]{3}) to ([A-Z]{3})$',
  );
  static final _zoneNote = RegExp(
    r'^Times shown in (.+?) time(?: and (.+?) time)?$',
  );
  String _zoneName(String name) => name == 'local'
      ? (messages['local time'] ?? 'local time')
      : _message('{0} time', [messages[name] ?? name]);

  static final _day = RegExp(
    r'\b(?:(Mon|Tue|Wed|Thu|Fri|Sat|Sun)[a-z]*, )?(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]* (\d{1,2})(?:, (20\d\d))?\b',
  );
  static final _month = RegExp(
    r'\b(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]* (20\d\d)\b',
  );
  static const _months = [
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
  String text(String source) {
    final normalized = source
        .replaceAll('\u00a0', ' ')
        .replaceAll('\u2060', '');
    if (normalized != source) return text(normalized);
    final exact = messages[source];
    if (exact != null) return exact;
    // Treat the fare's sample day as a single argument, including the
    // year. Translating only the embedded date leaves the tax terms behind.
    final date = _day.firstMatch(source);
    if (date != null && date[0] != source) {
      final key = source.replaceRange(date.start, date.end, '{0}');
      if (messages.containsKey(key)) return _message(key, [text(date[0]!)]);
    }
    final route = _airportRoute.firstMatch(source);
    if (route != null) {
      return _message("${route[1] ?? ''}{0} to {1}", [route[2]!, route[3]!]);
    }
    final clock = _timeLabel.firstMatch(source);
    if (clock != null) return _message('${clock[1]} {0}', [clock[2]!]);
    final zones = _zoneNote.firstMatch(source);
    if (zones != null) {
      final second = zones[2];
      return second == null
          ? _message('Times shown in {0}', [_zoneName(zones[1]!)])
          : _message('Times shown in {0} and {1}', [
              _zoneName(zones[1]!),
              _zoneName(second),
            ]);
    }
    // A hotel may have one cancellation fee and another amount due on site.
    // Treat each complete price as one slot, in its original currency.
    final prices = _money.allMatches(source).toList();
    if (prices.isNotEmpty) {
      if (prices.first[0] == source) return _formatPrice(prices.first);
      var index = 0;
      final key = source.replaceAllMapped(_money, (_) => '{${index++}}');
      final values = prices.map(_formatPrice).toList();
      if (messages.containsKey(key)) return _message(key, values);
      if (prices.length == 1) {
        for (final prefix in const [
          '{0} late fee until pick-up at ',
          '{0} fee until ',
          '{0} late fee until ',
        ]) {
          if (key.startsWith(prefix)) {
            return _message('$prefix{1}', [
              values.single,
              text(key.substring(prefix.length)),
            ]);
          }
        }
      }
    }
    // A compact rental timeline ends at the period, while a full receipt
    // adds either the refresh or the new-price action after it.
    for (final prefix in const [
      'Free cancellation ended at ',
      'The cancellation deadline passed at ',
    ]) {
      if (!source.startsWith(prefix)) continue;
      final end = source.indexOf('). ', prefix.length);
      if (end != -1) {
        return _message('$prefix{0}. {1}', [
          text(source.substring(prefix.length, end + 1)),
          text(source.substring(end + 3)),
        ]);
      }
      if (source.endsWith('.')) {
        return _message('$prefix{0}.', [
          text(source.substring(prefix.length, source.length - 1)),
        ]);
      }
    }
    for (final prefix in const [
      'Free until ',
      'Until ',
      'From then until pick-up at ',
      'Cancelling now, until pick-up at ',
    ]) {
      if (source.startsWith(prefix)) {
        final template = messages['$prefix{0}'];
        if (template != null) {
          return template.replaceAll(
            '{0}',
            text(source.substring(prefix.length)),
          );
        }
      }
    }
    final nums = <String>[];
    final key = source.replaceAllMapped(_number, (m) {
      nums.add(m[0]!);
      return '{${nums.length - 1}}';
    });
    final pattern = messages[key];
    if (pattern != null && nums.isNotEmpty) {
      return pattern.replaceAllMapped(
        _slot,
        (m) => nums.elementAtOrNull(int.parse(m[1]!)) ?? m[0]!,
      );
    }
    final parts = source.split(' · ');
    if (parts.length > 1) return parts.map(text).join(' · ');
    return source
        .replaceAllMapped(_money, _formatPrice)
        .replaceAllMapped(_zone, (m) => '(${_zoneName(m[1]!)})')
        .replaceAllMapped(
          _month,
          (m) => DateFormat.yMMMM(
            tag,
          ).format(DateTime.utc(int.parse(m[2]!), _months.indexOf(m[1]!) + 1)),
        )
        .replaceAllMapped(_day, (m) {
          final day = DateTime.utc(
            int.parse(m[4] ?? '2024'),
            _months.indexOf(m[2]!) + 1,
            int.parse(m[3]!),
          );
          return (m[4] == null
                  ? DateFormat.MMMd(tag)
                  : m[1] == null
                  ? DateFormat.yMMMd(tag)
                  : DateFormat.yMMMEd(tag))
              .format(day);
        });
  }
}
