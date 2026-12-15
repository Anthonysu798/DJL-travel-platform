import 'dart:ui';

import 'package:djl_travel/core/travel_diagnostics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Flutter crash handlers emit safe codes and generic fallback text',
    (tester) async {
      final framework = FlutterError.onError;
      final platform = PlatformDispatcher.instance.onError;
      final errorWidget = ErrorWidget.builder;
      final diagnostics = <String>[];
      const privateCanary = 'synthetic-private-crash-canary';
      final error = StateError(privateCanary);
      final stack = StackTrace.fromString(privateCanary);
      final details = FlutterErrorDetails(exception: error, stack: stack);
      late Widget fallback;

      try {
        installTravelDiagnostics(emit: diagnostics.add);
        FlutterError.reportError(details);
        expect(PlatformDispatcher.instance.onError?.call(error, stack), isTrue);
        fallback = ErrorWidget.builder(details);
      } finally {
        FlutterError.onError = framework;
        PlatformDispatcher.instance.onError = platform;
        ErrorWidget.builder = errorWidget;
      }

      expect(diagnostics, [
        'DJL_TRAVEL_FRAMEWORK_ERROR',
        'DJL_TRAVEL_UNHANDLED_ERROR',
      ]);
      expect(diagnostics.join(), isNot(contains(privateCanary)));
      await tester.pumpWidget(fallback);
      expect(
        find.text('This screen is unavailable. Go back and try again.'),
        findsOneWidget,
      );
      expect(find.textContaining(privateCanary), findsNothing);
    },
  );
}
