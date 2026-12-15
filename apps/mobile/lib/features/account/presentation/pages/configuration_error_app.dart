import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/material.dart';

import '../../../../app/travel_app.dart' show travelAppTheme;
import '../../../../core/travel_theme.dart';
import '../../../../ui/theme.dart';
import '../../../../ui/tokens.dart';
import '../widgets/account_controls.dart';

/// Shown instead of the app when the build's API address is unusable
/// (mobile.md 6.1): the system card, centred on the desk, with the safe
/// sentence (it never repeats the configured address) as a polite live
/// region. There is no Retry: nothing the traveler can do in the app fixes
/// a build.
class ConfigurationErrorApp extends StatelessWidget {
  const ConfigurationErrorApp({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      supportedLocales: languageNames.keys,
      localeListResolutionCallback: resolveLanguage,
      localizationsDelegates: delegates,
      title: 'DJL Travel',
      debugShowCheckedModeBanner: false,
      theme: travelAppTheme(),
      builder: (context, child) => AnnotatedRegion(
        value: TravelTheme.systemOverlayStyle,
        child: DjlReaderSettings(child: child ?? const SizedBox.shrink()),
      ),
      home: Scaffold(
        backgroundColor: DjlColor.desk,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(DjlSpace.gutter),
              child: SystemErrorCard(message),
            ),
          ),
        ),
      ),
    );
  }
}
