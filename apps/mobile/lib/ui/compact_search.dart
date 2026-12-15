import 'package:djl_travel/core/travel_palette.g.dart';
import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/travel_icons.dart';
import 'pressable.dart';
import 'ticket.dart' show TicketAlert;
import 'documents.dart' show KeptText, WordFit;
import 'tokens.dart';
import 'type.dart';

/// The Home card keeps the same three editable rows and submit area for
/// every product. At larger text sizes paired fields stack independently.
class CompactSearch extends StatelessWidget {
  const CompactSearch({
    required this.location,
    required this.dates,
    required this.party,
    required this.label,
    required this.onSubmit,
    required this.busy,
    this.error,
    this.footer,
    super.key,
  }) : _placeholder = false;

  /// Reserve the same submit area in the initial search skeleton. Keeping
  /// its label out of paint matters when motion is off or the sweep rests.
  const CompactSearch.placeholder({
    required this.location,
    required this.dates,
    required this.party,
    required this.label,
    super.key,
  }) : _placeholder = true,
       onSubmit = null,
       busy = false,
       error = null,
       footer = null;
  final bool _placeholder;
  final Widget location, dates, party;
  final String label;
  final VoidCallback? onSubmit;
  final bool busy;
  final String? error;
  final Widget? footer;

  static const divider = Divider(
    height: 1,
    thickness: .65,
    indent: 4,
    endIndent: 4,
    color: TravelPalette.rule,
  );
  static const corners = BorderRadius.all(Radius.circular(10));

  static Widget pair(
    BuildContext context,
    Widget first,
    Widget second, {
    Widget? between,
  }) {
    if (djlStacks(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, between ?? divider, second],
      );
    }
    return Row(
      children: [
        Expanded(flex: 52, child: first),
        between ??
            const SizedBox(
              height: 23,
              child: VerticalDivider(
                width: 1,
                thickness: .8,
                color: TravelPalette.fieldDivider,
              ),
            ),
        Expanded(flex: 48, child: second),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in [location, dates, party]) ...[
          divider,
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: row,
          ),
        ],
        divider,
        if (error case final message?)
          TicketAlert(
            message: message,
            grow: Duration.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Semantics(
                container: true,
                liveRegion: true,
                excludeSemantics: true,
                label: trCopy(context, 'Error: $message'),
                child: Text(
                  trCopy(context, message),
                  style: t.geist(13, 550, color: DjlColor.error),
                ),
              ),
            ),
          ),
        Pressable(
          selectionClick: true,
          borderRadius: corners,
          onTap: busy ? null : onSubmit,
          child: Container(
            constraints: const BoxConstraints(minHeight: 43),
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: corners,
              color: onSubmit == null && !busy
                  ? DjlColor.desk
                  : TravelPalette.travelYellow,
            ),
            child: Visibility(
              maintainState: true,
              maintainSize: true,
              maintainAnimation: true,
              visible: !_placeholder,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (busy)
                    const SizedBox.square(
                      dimension: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: DjlColor.ink,
                      ),
                    )
                  else
                    const TravelIcon(
                      TravelIcons.search,
                      size: 19,
                      color: DjlColor.ink,
                      strokeWidth: 1.8,
                    ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Semantics(
                      liveRegion: busy,
                      child: Text(
                        trCopy(context, label),
                        textAlign: TextAlign.center,
                        style: t.geist(
                          17,
                          600,
                          height: 1.22,
                          trackingEm: -.015,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ?footer,
      ],
    );
  }
}

class CompactField extends StatelessWidget {
  const CompactField(
    this.value, {
    required this.onTap,
    this.caption,
    this.icon,
    this.chevron = false,
    this.focus,
    this.spoken,
    this.narrow,
    this.inset = false,
    super.key,
  });
  final String value;
  final String? caption, spoken;

  /// Alternate two-line rendering of the same value. For a long airport,
  /// the code moves next to From or To so the city keeps the full line.
  final ({String caption, String value})? narrow;
  final TravelIconData? icon;
  final VoidCallback? onTap;
  final bool chevron, inset;
  final FocusNode? focus;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final small = MediaQuery.sizeOf(context).width < 360;
    final stack = djlStacks(context);
    final style = t.geist(15.5, 565, height: 1.18, trackingEm: -.015);
    Widget labels(String? title, String detail, {bool wrap = false}) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          Text(
            trCopy(context, title),
            style: t.geist(
              12,
              440,
              height: 1.18,
              trackingEm: -.01,
              color: TravelPalette.fieldLabel,
            ),
          ),
          const SizedBox(height: 2),
        ],
        KeptText(
          detail,
          plainWhenSafe: true,
          maxLines: stack || wrap ? null : 1,
          overflow: stack || wrap
              ? TextOverflow.visible
              : TextOverflow.ellipsis,
          style: style,
        ),
      ],
    );
    final alternative = narrow;
    return Pressable(
      minSize: 52,
      selectionClick: true,
      borderRadius: CompactSearch.corners,
      focusNode: focus,
      alignment: Alignment.centerLeft,
      onTap: onTap,
      semanticLabel: spoken,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            if (icon case final glyph?)
              SizedBox(
                width: small || (alternative != null && !stack) ? 35 : 50,
                child: Align(
                  alignment: const Alignment(-.33, 0),
                  child: TravelIcon(
                    glyph,
                    size: 20,
                    color: DjlColor.ink,
                    strokeWidth: 1.75,
                  ),
                ),
              )
            else if (inset && !stack)
              SizedBox(width: small ? 12 : 32),
            Expanded(
              child: alternative == null || stack
                  ? labels(caption, value)
                  : LayoutBuilder(
                      builder: (context, box) {
                        final line = TextPainter(
                          text: TextSpan(
                            text: trCopy(context, value),
                            style: WordFit.resolve(context, style),
                          ),
                          textScaler: MediaQuery.textScalerOf(context),
                          textDirection: Directionality.of(context),
                          maxLines: 1,
                        )..layout();
                        final fits = line.width.ceil() <= box.maxWidth;
                        line.dispose();
                        return fits
                            ? labels(caption, value)
                            : labels(
                                alternative.caption,
                                alternative.value,
                                wrap: true,
                              );
                      },
                    ),
            ),
            if (chevron) ...[
              const TravelIcon(
                TravelIcons.next,
                size: 17,
                color: DjlColor.ink,
                strokeWidth: 2.2,
              ),
              const SizedBox(width: 5),
            ],
          ],
        ),
      ),
    );
  }
}
