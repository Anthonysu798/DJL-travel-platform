/// The navigation bar of a pushed screen (docs/design/mobile.md 3.1 and 6):
/// on iOS a glass back circle and a centred title, on Android the Material
/// back arrow and a left-aligned title.
library;

import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/cupertino.dart' show CupertinoSheetRoute;
import 'package:flutter/material.dart';

import '../../core/travel_icons.dart';
import '../actions.dart';
import '../pressable.dart' show PressScale;
import '../tokens.dart';
import '../type.dart';
import 'sections.dart';

/// Navigation titles follow the reader's text size up to this factor and
/// then scale down to fit one line, so a title is never cut off and the bar
/// keeps its platform height.
const djlNavTitleTextScaleCap = 1.3;

/// The top bar of a pushed screen. It sits on the page ground, under the
/// status bar, and shows:
///
/// * Back when the route can be dismissed: on iOS the 44 pt glass circle
///   (with the "Back" tooltip that the platform's own back button has), on
///   Android the Material [BackButton] with the Hugeicons arrow. Both pop
///   through the route, so a [PopScope] that holds Back (a payment being
///   checked) holds this control too.
/// * [title], the screen's landmark (mobile.md 3.5): exactly one `Text`, a
///   header that also names the route, so screen readers land on it after a
///   push. iOS centres it in 17 / 650; Android aligns it left in 20 / 640.
/// * or [middle] instead of the title (the results' search stub), which
///   takes the remaining width and may grow taller at large text.
/// * [trailing] actions (48 dp icon buttons on Android).
///
/// [hairline] draws the bottom hairline once content has scrolled under the
/// bar.
///
/// A screen presented as a sheet (the iOS large-detent sheet) or a
/// full-screen dialog (Android) dismisses instead of going back
/// ([leading], PM decision 89, mobile.md 3.3): on iOS a grabber over the
/// bar and a "Cancel" (or "Close") text action at its start; on Android the
/// Material Close at its start, with the route's predictive Back. Both pop
/// with no result, so the value under the sheet is unchanged.
/// [DjlNavBar.sheetLeadingOf] picks it from the route the bar sits in.
///
/// Over a photograph ([overPhoto], the offer detail's hero) the bar is
/// transparent: Back sits on a frosted disc on both platforms and the
/// title, still the route's name in the tree, is drawn at [titleOpacity]
/// (faded in once the photograph has scrolled away).
class DjlNavBar extends StatelessWidget {
  const DjlNavBar({
    this.title,
    this.middle,
    this.trailing = const [],
    this.background = DjlColor.desk,
    this.hairline = false,
    this.onBack,
    this.leading = DjlBarLeading.back,
    this.overPhoto = false,
    this.titleOpacity = 1,
    super.key,
  }) : assert(title == null || middle == null, 'Pass a title or a middle.');

  final String? title;
  final Widget? middle;
  final List<Widget> trailing;
  final Color background;
  final bool hairline;

  /// Replaces the default Back (pop this route), or the sheet's Cancel or
  /// Close.
  final VoidCallback? onBack;

  /// Back (a pushed page), or a sheet's Cancel or Close.
  final DjlBarLeading leading;

  /// Draws Back on a frosted disc for a bar over a photograph; pair it with
  /// a transparent [background].
  final bool overPhoto;

  /// The title's opacity (it stays in the semantics tree at any value).
  final double titleOpacity;

  /// The height of the bar under the status bar: 56 on iOS, 64 on Android.
  static double heightOf(BuildContext context) =>
      djlCupertino(context) ? 56.0 : 64.0;

  /// Whether the route around [context] is presented as a sheet or a
  /// full-screen dialog rather than pushed as a page.
  static bool presentedAsSheet(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route is CupertinoSheetRoute) return true;
    return route is PageRoute && route.fullscreenDialog;
  }

  /// [sheet] (Cancel by default) when the route around [context] is
  /// presented as a sheet or a full-screen dialog, otherwise Back.
  static DjlBarLeading sheetLeadingOf(
    BuildContext context, {
    DjlBarLeading sheet = DjlBarLeading.cancel,
  }) => presentedAsSheet(context) ? sheet : DjlBarLeading.back;

  @override
  Widget build(BuildContext context) {
    final ios = djlCupertino(context);
    final top = MediaQuery.paddingOf(context).top;
    final sheet = leading != DjlBarLeading.back;
    final canPop = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final Widget? back;
    if (sheet) {
      back = ios
          ? _SheetTextAction(leading: leading, onPressed: onBack)
          : _SheetClose(onPressed: onBack);
    } else if (canPop || onBack != null) {
      back = ios
          ? _GlassBack(onBack: onBack)
          : _MaterialBack(onBack: onBack, disc: overPhoto);
    } else {
      back = null;
    }
    final height = heightOf(context);
    final Widget bar;
    if (middle case final middle?) {
      bar = ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            ios || back == null ? DjlSpace.md : DjlSpace.xxs,
            DjlSpace.xxs,
            DjlSpace.md,
            DjlSpace.xxs,
          ),
          child: Row(
            children: [
              ?back,
              if (back != null) SizedBox(width: ios ? 10 : DjlSpace.xxs),
              Expanded(child: middle),
              ...trailing,
            ],
          ),
        ),
      );
    } else {
      bar = SizedBox(
        height: height,
        child: Padding(
          // Over a photograph Back sits on its disc 16 pt in, as on iOS.
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: ios || overPhoto ? DjlSpace.md : DjlSpace.xxs,
          ),
          child: NavigationToolbar(
            leading: back,
            middle: title == null
                ? null
                : _Title(title!, ios: ios, opacity: titleOpacity),
            trailing: trailing.isEmpty
                ? null
                : Row(mainAxisSize: MainAxisSize.min, children: trailing),
            centerMiddle: ios,
            middleSpacing: ios ? DjlSpace.sm : DjlSpace.lg,
          ),
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        border: Border(
          bottom: BorderSide(
            color: hairline
                ? djlHairline(context)
                : djlHairline(context).withValues(alpha: 0),
          ),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.only(top: top),
        child: sheet && ios
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [const DjlGrabber(), bar],
              )
            : bar,
      ),
    );
  }
}

/// How a screen's top bar leaves it ([DjlNavBar.leading]).
enum DjlBarLeading {
  /// A pushed page: the iOS glass back circle, the Android back arrow.
  back,

  /// A sheet or full-screen dialog that discards a choice (a picker): iOS
  /// "Cancel", Android Close.
  cancel,

  /// A sheet or full-screen dialog with nothing to discard: iOS "Close",
  /// Android Close.
  close,
}

/// The iOS sheet's grabber: decoration only (the whole sheet drags), 36 by
/// 5 with 6 pt above it; Control Border under Increase Contrast.
class DjlGrabber extends StatelessWidget {
  const DjlGrabber({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Center(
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
  );
}

class _Title extends StatelessWidget {
  const _Title(this.text, {required this.ios, this.opacity = 1});

  final String text;
  final bool ios;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final Widget title = Semantics(
      header: true,
      namesRoute: true,
      child: Text(
        trCopy(context, text),
        maxLines: 1,
        style: ios ? t.headline : t.appBarTitle,
      ),
    );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: djlNavTitleTextScaleCap,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: ios ? Alignment.center : AlignmentDirectional.centerStart,
        child: opacity >= 1
            ? title
            : Opacity(
                opacity: opacity.clamp(0, 1),
                // The landmark is read whatever is drawn.
                alwaysIncludeSemantics: true,
                child: title,
              ),
      ),
    );
  }
}

/// iOS sheet: "Cancel" (or "Close") as a plain text action at the bar's
/// start, 44 pt tall, in the headline size. Like every control it scales to
/// 0.96 while pressed (static under reduced motion).
class _SheetTextAction extends StatefulWidget {
  const _SheetTextAction({required this.leading, this.onPressed});

  final DjlBarLeading leading;
  final VoidCallback? onPressed;

  @override
  State<_SheetTextAction> createState() => _SheetTextActionState();
}

class _SheetTextActionState extends State<_SheetTextAction> {
  final _states = WidgetStatesController();

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final words = MaterialLocalizations.of(context);
    final label = widget.leading == DjlBarLeading.close
        ? words.closeButtonTooltip
        : words.cancelButtonLabel;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: djlNavTitleTextScaleCap,
      child: PressScale(
        controller: _states,
        child: TextButton(
          onPressed: widget.onPressed ?? () => Navigator.maybePop(context),
          statesController: _states,
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(
              Size(DjlSpace.targetIos, DjlSpace.targetIos),
            ),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 4),
            ),
            foregroundColor: const WidgetStatePropertyAll(DjlColor.ink),
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            textStyle: WidgetStatePropertyAll(t.geist(17, 520, height: 1.2)),
          ),
          child: Text(trCopy(context, label), maxLines: 1),
        ),
      ),
    );
  }
}

/// Android full-screen dialog: the Material Close (48 dp, "Close" tooltip)
/// drawing the Hugeicons cross.
class _SheetClose extends StatelessWidget {
  const _SheetClose({this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: trCopy(
      context,
      MaterialLocalizations.of(context).closeButtonTooltip,
    ),
    onPressed: onPressed ?? () => Navigator.maybePop(context),
    icon: const TravelIcon(
      TravelIcons.close,
      size: 24,
      color: DjlColor.ink,
      strokeWidth: 2,
    ),
  );
}

/// iOS 26: back is a glass circle over the content.
class _GlassBack extends StatelessWidget {
  const _GlassBack({this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final label = MaterialLocalizations.of(context).backButtonTooltip;
    return Tooltip(
      message: trCopy(context, label),
      excludeFromSemantics: true,
      child: FrostedCircle(
        icon: TravelIcons.back,
        label: label,
        onPressed: onBack ?? () => Navigator.maybePop(context),
      ),
    );
  }
}

/// Android: the Material back button (48 dp, "Back" tooltip, predictive
/// Back aware) drawing the Hugeicons arrow; over a photograph ([disc]) it
/// sits on a frosted disc so it reads on any image.
class _MaterialBack extends StatelessWidget {
  const _MaterialBack({this.onBack, this.disc = false});

  final VoidCallback? onBack;
  final bool disc;

  @override
  Widget build(BuildContext context) {
    final button = ActionIconTheme(
      data:
          ActionIconTheme.of(
            context,
          )?.copyWith(backButtonIconBuilder: _backArrow) ??
          const ActionIconThemeData(backButtonIconBuilder: _backArrow),
      child: BackButton(onPressed: onBack, color: DjlColor.ink),
    );
    if (!disc) return button;
    final contrast = djlHighContrast(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: contrast ? DjlColor.paper : DjlColor.frost,
        boxShadow: DjlShadow.float,
        border: contrast ? Border.all(color: DjlColor.control) : null,
      ),
      child: button,
    );
  }
}

Widget _backArrow(BuildContext context) => const TravelIcon(
  TravelIcons.backArrow,
  size: 24,
  color: DjlColor.ink,
  strokeWidth: 2,
);

/// The app-wide action icons: Material's own back and close buttons (a
/// stock [AppBar] on a screen no package has restyled yet, a full-screen
/// dialog) draw Hugeicons glyphs instead of the Material icon font. Applied
/// through the theme by the app.
const djlActionIcons = ActionIconThemeData(
  backButtonIconBuilder: _backArrow,
  closeButtonIconBuilder: _closeGlyph,
);

Widget _closeGlyph(BuildContext context) => const TravelIcon(
  TravelIcons.close,
  size: 24,
  color: DjlColor.ink,
  strokeWidth: 2,
);
