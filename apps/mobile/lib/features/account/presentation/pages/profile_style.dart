import '../../../../core/travel_icons.dart';
import 'package:djl_travel/core/travel_palette.g.dart';
import '../../../../core/travel_navigation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../ui/ui.dart';
import '../../../../core/feedback.dart';
import '../../../../core/i18n.dart';

final profileMode = ValueNotifier<String>('Light');

class ProfileTheme extends StatelessWidget {
  const ProfileTheme(this.child, {super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: profileMode,
    builder: (context, mode, _) {
      final dark =
          mode == 'Dark' ||
          mode == 'System' &&
              MediaQuery.platformBrightnessOf(context) == Brightness.dark;
      final ink = dark ? DjlColor.paper : DjlColor.ink;
      final paper = dark ? TravelPalette.labelStrong : DjlColor.paper;
      final ground = dark ? DjlColor.ink : TravelPalette.quietSurface;
      final colors =
          ColorScheme.fromSeed(
            seedColor: DjlColor.lemon,
            brightness: dark ? Brightness.dark : Brightness.light,
          ).copyWith(
            surface: paper,
            onSurface: ink,
            primary: dark ? DjlColor.lemon : ink,
            onPrimary: dark ? DjlColor.ink : paper,
          );
      return Theme(
        data: ThemeData(
          bottomSheetTheme: BottomSheetThemeData(
            backgroundColor: paper,
            surfaceTintColor: Colors.transparent,
          ),
          fontFamily: 'Geist',
          colorScheme: colors,
          scaffoldBackgroundColor: ground,
          appBarTheme: AppBarTheme(
            backgroundColor: ground,
            foregroundColor: ink,
            surfaceTintColor: Colors.transparent,
            centerTitle: true,
            titleTextStyle: TextStyle(
              fontFamily: 'Geist',
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 52),
              textStyle: const TextStyle(
                fontFamily: 'Geist',
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: paper,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 17,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(28),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(28),
              borderSide: BorderSide(color: ink),
            ),
          ),
        ),
        child: DefaultTextStyle(
          style: TextStyle(fontFamily: 'Geist', fontSize: 15, color: ink),
          child: child,
        ),
      );
    },
  );
}

Future<T?> profilePush<T>(BuildContext c, Widget page) {
  TravelFeedback.selectionClick();
  return travelNavigator(
    c,
  ).push<T>(MaterialPageRoute(builder: (_) => ProfileTheme(page)));
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen(this.title, this.children, {this.footer, super.key});
  final String title;
  final List<Widget> children;
  final Widget? footer;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(trCopy(context, title)),
      leading: Center(
        child: IconButton.filledTonal(
          style: IconButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.surface,
            foregroundColor: Theme.of(context).colorScheme.onSurface,
          ),
          onPressed: () => Navigator.pop(context),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: const TravelIcon(TravelIcons.backArrow, size: 21),
        ),
      ),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 22, 18, 32),
                  children: children,
                ),
              ),
              if (footer != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                  child: footer,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class SettingsGroup extends StatelessWidget {
  const SettingsGroup(this.rows, {super.key});
  final List<Widget> rows;
  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0)
            Divider(
              indent: 65,
              endIndent: 14,
              height: 1,
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: .08),
            ),
          row,
        ],
      ],
    ),
  );
}

class ProfileRow extends StatelessWidget {
  const ProfileRow(
    this.icon,
    this.label,
    this.tap, {
    this.value,
    this.selected,
    super.key,
  });
  final TravelIconData icon;
  final String label;
  final VoidCallback? tap;
  final String? value;
  final bool? selected;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      button: tap != null,
      selected: selected,
      child: InkWell(
        onTap: tap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 62),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: selected == true
                      ? DjlColor.lemon
                      : theme.scaffoldBackgroundColor,
                  foregroundColor: selected == true
                      ? DjlColor.ink
                      : theme.colorScheme.onSurface,
                  child: TravelIcon(icon, size: 21),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    spacing: 8,
                    overflowSpacing: 3,
                    children: [
                      FitText(
                        label,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          letterSpacing: -.25,
                        ),
                      ),
                      if (value case final detail?)
                        FitText(
                          detail,
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ),
                if (tap != null && selected == false)
                  const SizedBox.square(dimension: 20)
                else if (tap != null)
                  TravelIcon(
                    selected == null ? TravelIcons.next : TravelIcons.check,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ProfileOptions extends StatelessWidget {
  const ProfileOptions(this.title, this.options, this.description, {super.key});
  final String title, description;
  final Map<String, TravelIconData> options;
  @override
  Widget build(BuildContext context) {
    final language = title == 'Language', theme = title == 'Theme';
    return ValueListenableBuilder(
      valueListenable: theme ? profileMode : TravelFeedback.preference,
      builder: (c, choice, _) => ProfileScreen(title, [
        SettingsGroup([
          for (final entry in options.entries)
            ProfileRow(
              entry.value,
              entry.key,
              () async {
                if (language) {
                  await saveTravelLanguage(
                    c,
                    languageNames.keys.firstWhere(
                      (l) => languageNames[l] == entry.key,
                    ),
                  );
                } else {
                  try {
                    await SharedPreferencesAsync().setString(
                      theme ? 'djl.profileTheme' : 'djl.haptics',
                      entry.key,
                    );
                    (theme ? profileMode : TravelFeedback.preference).value =
                        entry.key;
                  } catch (_) {
                    if (c.mounted) {
                      ScaffoldMessenger.of(c).showSnackBar(
                        const SnackBar(
                          content: Text('Could not save preference.'),
                        ),
                      );
                    }
                    return;
                  }
                }
                TravelFeedback.mediumImpact();
              },
              selected: language
                  ? entry.key ==
                        (languageNames[Localizations.localeOf(c)] ?? 'English')
                  : choice == entry.key,
            ),
        ]),
        const SizedBox(height: 16),
        Text(
          trCopy(c, description),
          style: TextStyle(
            height: 1.5,
            color: Theme.of(c).colorScheme.onSurfaceVariant,
          ),
        ),
      ]),
    );
  }
}
