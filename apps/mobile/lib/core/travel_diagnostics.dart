import 'dart:ui';

import 'package:flutter/material.dart';

import 'travel_theme.dart';

void installTravelDiagnostics({void Function(String)? emit}) {
  final record = emit ?? debugPrint;
  FlutterError.onError = (_) => record('DJL_TRAVEL_FRAMEWORK_ERROR');
  PlatformDispatcher.instance.onError = (_, _) {
    record('DJL_TRAVEL_UNHANDLED_ERROR');
    return true;
  };
  ErrorWidget.builder = (_) => const Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: TravelTheme.paper,
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'This screen is unavailable. Go back and try again.',
            style: TextStyle(color: TravelTheme.ink, fontSize: 16),
          ),
        ),
      ),
    ),
  );
}
