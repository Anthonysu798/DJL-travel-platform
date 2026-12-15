import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/travel_icons.dart';
import '../../../../ui/actions.dart';
import '../../../../ui/shell/shell.dart';
import '../../../../ui/tokens.dart';
import '../../../../ui/type.dart';

/// The body of a [DjlFormSheetRoute]: the platform's dismiss control, the
/// sheet's title, the form in a scrolling column, and an optional pinned
/// [footer] (the form error and the Ink primary) that rides the keyboard.
/// Without a footer the whole form, its primary included, is the one
/// scrolling column (the sign-in sheet, R13).
///
/// * iOS: a grabber at the top and the 44 pt glass Close circle at the end.
/// * Android: the full-screen dialog's 48 dp Close at the start.
///
/// [title] is the sheet's landmark (mobile.md 3.5): one header text, in its
/// own semantics node, that also names the route, so screen readers land on
/// it when the sheet rises. Every line of the form is a node of its own too
/// (a lead, a caption, each field with its helper as the hint), read where
/// it sits: a plain [Text] among [children] never joins the heading or the
/// line beside it, so it needs no wrapper.
/// Close, Back, the swipe down and Escape all dismiss the sheet with no
/// result.
class FormSheet extends StatelessWidget {
  const FormSheet({
    required this.title,
    required this.children,
    this.footer,
    super.key,
  });

  final String title;

  /// The form, under the title.
  final List<Widget> children;

  /// Pinned under the form, above the keyboard and the home indicator. When
  /// null, nothing is pinned: the column scrolls down to the home indicator.
  final Widget? footer;

  /// The widest the form grows (iPad and tablet sheets, mobile.md 3.6).
  static const maxWidth = 560.0;

  @override
  Widget build(BuildContext context) {
    final ios = djlCupertino(context);
    final t = DjlType.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final footer = this.footer;
    Widget column(Widget child) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
    return Scaffold(
      backgroundColor: DjlColor.paper,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        top: !ios,
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ios ? const _SheetHeader() : const _DialogHeader(),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        DjlSpace.gutter,
                        ios ? 0 : DjlSpace.xxs,
                        DjlSpace.gutter,
                        footer == null
                            ? math.max(bottomInset, DjlSpace.md) + DjlSpace.xl
                            : DjlSpace.xl,
                      ),
                      children: [
                        column(
                          // Each line below is its own node: the form's
                          // loose lines (a lead, a caption) never merge into
                          // one another or into the heading.
                          Semantics(
                            container: true,
                            explicitChildNodes: true,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Its own node, so the route's name is the
                                // title alone. A title keeps the 1.5x title
                                // cap (PM decision 129 (14)).
                                Semantics(
                                  container: true,
                                  header: true,
                                  namesRoute: true,
                                  child: FitText.title(
                                    trCopy(context, title),
                                    style: t.geist(
                                      28,
                                      780,
                                      height: 1.08,
                                      trackingEm: -.03,
                                    ),
                                  ),
                                ),
                                ...children,
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: DjlSpace.md,
                    child: ScrollEdgeFade(ground: DjlColor.paper),
                  ),
                ],
              ),
            ),
            if (footer != null)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  DjlSpace.gutter,
                  DjlSpace.xs,
                  DjlSpace.gutter,
                  math.max(bottomInset, DjlSpace.md),
                ),
                child: column(footer),
              ),
          ],
        ),
      ),
    );
  }
}

/// iOS: the grabber (decoration; the whole sheet drags) and the glass Close.
class _SheetHeader extends StatelessWidget {
  const _SheetHeader();

  @override
  Widget build(BuildContext context) {
    final close = MaterialLocalizations.of(context).closeButtonTooltip;
    return SizedBox(
      height: 64,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: ExcludeSemantics(
                child: Container(
                  width: 36,
                  height: 5,
                  decoration: BoxDecoration(
                    color: djlHighContrast(context)
                        ? DjlColor.control
                        : DjlColor.control.withValues(alpha: .5),
                    borderRadius: BorderRadius.circular(DjlRadius.pill),
                  ),
                ),
              ),
            ),
          ),
          PositionedDirectional(
            end: DjlSpace.md,
            top: 14,
            child: Tooltip(
              message: trCopy(context, close),
              excludeFromSemantics: true,
              child: FrostedCircle(
                icon: TravelIcons.close,
                label: close,
                onPressed: () => Navigator.maybePop(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Android: the full-screen dialog's Close at the start of its top bar.
class _DialogHeader extends StatelessWidget {
  const _DialogHeader();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: DjlSpace.xxs),
          child: IconButton(
            tooltip: trCopy(
              context,
              MaterialLocalizations.of(context).closeButtonTooltip,
            ),
            onPressed: () => Navigator.maybePop(context),
            icon: const TravelIcon(
              TravelIcons.close,
              size: 24,
              color: DjlColor.ink,
              strokeWidth: 2,
            ),
          ),
        ),
      ),
    );
  }
}
