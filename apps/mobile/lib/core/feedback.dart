import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class TravelFeedback {
  static final preference = ValueNotifier<String>('Standard');
  static Future<void> restore() async {
    try {
      preference.value =
          await SharedPreferencesAsync().getString('djl.haptics') ?? 'Standard';
    } on PlatformException {
      return;
    }
  }

  static Future<void> selectionClick() => _play(HapticFeedback.selectionClick);
  static Future<void> lightImpact() => _play(HapticFeedback.lightImpact);
  static Future<void> mediumImpact() => _play(HapticFeedback.mediumImpact);
  static Future<void> heavyImpact() => _play(HapticFeedback.heavyImpact);
  static Future<void> _play(Future<void> Function() action) async {
    switch (preference.value) {
      case 'Off':
        return;
      case 'Light':
        await HapticFeedback.selectionClick();
      default:
        await action();
    }
  }
}
