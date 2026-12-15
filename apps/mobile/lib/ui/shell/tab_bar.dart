/// Full-width travel navigation on phones, with the same destinations
/// presented as a rail on larger Android screens.
library;

import 'package:djl_travel/core/travel_palette.g.dart';
import 'package:djl_travel/core/feedback.dart';
import 'dart:ui' show SemanticsRole;

import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../core/travel_icons.dart';
import '../pressable.dart';
import '../tokens.dart';
import '../type.dart';
import 'sections.dart';

const djlTabTextScaleCap = 1.5;

/// The opaque fill continues through the home indicator inset.
/// [style] and [ground] remain accepted for callers of the prior styles.
class DjlTabBar extends StatelessWidget {
  const DjlTabBar({
    required this.selected,
    required this.onSelected,
    this.ground = DjlColor.paper,
    this.style,
    super.key,
  });

  final DjlSection selected;
  final ValueChanged<DjlSection> onSelected;
  final Color ground;
  final DjlTabBarStyle? style;

  void _select(DjlSection section) {
    TravelFeedback.selectionClick();
    onSelected(section);
  }

  @override
  Widget build(BuildContext context) {
    const sections = DjlSection.values;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: djlTabTextScaleCap,
      child: Semantics(
        role: SemanticsRole.tabBar,
        container: true,
        explicitChildNodes: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: DjlColor.paper,
            border: Border(
              top: BorderSide(
                width: .8,
                color: djlHighContrast(context)
                    ? DjlColor.control
                    : TravelPalette.tabDivider,
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cell = constraints.maxWidth / sections.length;
                final marker = (cell * .65).clamp(0.0, 76.0);
                return Stack(
                  children: [
                    Row(
                      children: [
                        for (final section in sections)
                          Expanded(
                            child: _TabItem(
                              section: section,
                              selected: section == selected,
                              onTap: () => _select(section),
                            ),
                          ),
                      ],
                    ),
                    AnimatedPositionedDirectional(
                      duration: DjlMotion.of(context, DjlMotion.state),
                      curve: DjlMotion.ease,
                      top: 0,
                      start: selected.index * cell + (cell - marker) / 2,
                      width: marker,
                      height: 2.5,
                      child: const IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: TravelPalette.black,
                            borderRadius: BorderRadius.vertical(
                              bottom: Radius.circular(2),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.section,
    required this.selected,
    required this.onTap,
  });

  final DjlSection section;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final color = selected ? TravelPalette.black : t.secondary;
    final label = trCopy(context, section.label);
    return MergeSemantics(
      child: Semantics(
        role: SemanticsRole.tab,
        selected: selected,
        child: Pressable(
          onTap: onTap,
          selected: selected,
          semanticLabel: label,
          semanticHint: MaterialLocalizations.of(context).tabLabel(
            tabIndex: section.index + 1,
            tabCount: DjlSection.values.length,
          ),
          minSize: 54,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(3, 7, 3, 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TravelIcon(
                  selected ? section.selectedIcon : section.icon,
                  size: 23,
                  color: color,
                  strokeWidth: section == DjlSection.home && selected
                      ? 1
                      : selected
                      ? 2
                      : 1.75,
                ),
                const SizedBox(height: 2),
                FitText.title(
                  label,
                  textAlign: TextAlign.center,
                  style: t.geist(
                    13.8,
                    selected ? 755 : 545,
                    height: 1.16,
                    trackingEm: -.02,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DjlNavigationRail extends StatelessWidget {
  const DjlNavigationRail({
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final DjlSection selected;
  final ValueChanged<DjlSection> onSelected;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: djlTabTextScaleCap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: DjlColor.paper,
          border: BorderDirectional(
            end: BorderSide(color: djlHairline(context)),
          ),
        ),
        child: SafeArea(
          right: false,
          child: NavigationRail(
            backgroundColor: Colors.transparent,
            selectedIndex: selected.index,
            labelType: NavigationRailLabelType.all,
            groupAlignment: -1,
            minWidth: 88,
            scrollable: true,
            useIndicator: true,
            indicatorColor: TravelPalette.softRule,
            selectedLabelTextStyle: t.geist(
              13,
              755,
              color: TravelPalette.black,
            ),
            unselectedLabelTextStyle: t.geist(13, 545, color: t.secondary),
            onDestinationSelected: (index) {
              TravelFeedback.selectionClick();
              onSelected(DjlSection.values[index]);
            },
            leading: const SizedBox(height: DjlSpace.xs),
            destinations: [
              for (final section in DjlSection.values)
                NavigationRailDestination(
                  icon: TravelIcon(section.icon, color: t.secondary),
                  selectedIcon: TravelIcon(
                    section.selectedIcon,
                    color: TravelPalette.black,
                  ),
                  label: Text(trCopy(context, section.label)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
