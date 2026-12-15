/// Press feedback: the touch counterpart of the web's hover lift (DESIGN.md
/// Hover Lift Rule on native). Controls scale to 0.96 and whole cards to 0.98
/// over 160 ms; the animation is implicit, so releasing mid-press returns
/// from wherever it is, and it is static under reduced motion.
library;

import 'package:djl_travel/core/feedback.dart';
import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import 'tokens.dart';

/// A tappable region with the DJL press scale, a keyboard focus ring and a
/// minimum target (44 pt on iOS, 48 dp on Android).
///
/// It is one semantics button. With [semanticLabel] the child's own
/// semantics are replaced by that label (a card reads as one sentence);
/// without it the child's text names the button. A null [onTap] disables it
/// and says so to assistive technology.
class Pressable extends StatefulWidget {
  const Pressable({
    required this.child,
    this.onTap,
    this.semanticLabel,
    this.semanticHint,
    this.selected,
    this.pressedScale = DjlMotion.pressScale,
    this.minSize,
    this.borderRadius = const BorderRadius.all(Radius.circular(DjlRadius.pill)),
    this.selectionClick = false,
    this.button = true,
    this.invalid = false,
    this.alignment = Alignment.center,
    this.customSemanticsActions,
    this.focusNode,
    super.key,
  });

  /// A whole card: the gentler 0.98 press.
  const Pressable.card({
    required this.child,
    this.onTap,
    this.semanticLabel,
    this.semanticHint,
    this.selected,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(DjlRadius.document),
    ),
    this.customSemanticsActions,
    this.focusNode,
    super.key,
  }) : pressedScale = DjlMotion.cardPressScale,
       minSize = 0,
       selectionClick = false,
       button = true,
       invalid = false,
       alignment = Alignment.center;

  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final String? semanticHint;

  /// Whether this control is the selected one of a group (tabs, segments).
  final bool? selected;
  final double pressedScale;

  /// The minimum target; defaults to the platform's (44 or 48).
  final double? minSize;

  /// The shape of the keyboard focus ring.
  final BorderRadius borderRadius;

  /// Plays the platform selection click (switches, chips, steppers).
  final bool selectionClick;
  final bool button;

  /// Marks the control invalid for assistive technology (a ticket cell whose
  /// value was refused); pair it with a [semanticHint] carrying the message.
  final bool invalid;

  /// Where the child sits when the region is wider or taller than it (a
  /// ticket cell keeps its text at the start).
  final AlignmentGeometry alignment;
  final Map<CustomSemanticsAction, VoidCallback>? customSemanticsActions;
  final FocusNode? focusNode;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  bool _focused = false;

  bool get _enabled => widget.onTap != null;

  void _press(bool down) {
    if (!_enabled || _down == down) return;
    setState(() => _down = down);
  }

  void _activate() {
    final onTap = widget.onTap;
    if (onTap == null) return;
    if (widget.selectionClick) TravelFeedback.selectionClick();
    onTap();
  }

  @override
  Widget build(BuildContext context) {
    final still = DjlMotion.reduced(context);
    final min = widget.minSize ?? DjlSpace.target(context);
    final label = widget.semanticLabel;
    Widget body = AnimatedScale(
      scale: _down && !still ? widget.pressedScale : 1,
      duration: DjlMotion.press,
      curve: DjlMotion.ease,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: min, minHeight: min),
        child: Align(
          alignment: widget.alignment,
          widthFactor: 1,
          heightFactor: 1,
          child: widget.child,
        ),
      ),
    );
    if (_focused) {
      body = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: widget.borderRadius,
          border: Border.all(color: DjlColor.focus, width: 2),
        ),
        child: body,
      );
    }
    final node = Semantics(
      container: true,
      button: widget.button,
      enabled: _enabled,
      selected: widget.selected,
      label: trCopy(context, label),
      hint: trCopy(context, widget.semanticHint),
      validationResult: widget.invalid
          ? SemanticsValidationResult.invalid
          : SemanticsValidationResult.none,
      excludeSemantics: label != null,
      onTap: _enabled ? _activate : null,
      customSemanticsActions: widget.customSemanticsActions,
      child: FocusableActionDetector(
        focusNode: widget.focusNode,
        enabled: _enabled,
        mouseCursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          onTap: _enabled ? _activate : null,
          child: body,
        ),
      ),
    );
    // Without its own label, the child's text names the button: merged
    // into one node, so it is read once, as a button.
    return label == null ? MergeSemantics(child: node) : node;
  }
}

/// Scales a Material button to [scale] while it is pressed, read from the
/// button's own [WidgetStatesController], so the press feedback follows the
/// button's gesture handling exactly (a drag that cancels the press also
/// ends the scale).
class PressScale extends StatefulWidget {
  const PressScale({
    required this.controller,
    required this.child,
    this.scale = DjlMotion.pressScale,
    super.key,
  });

  final WidgetStatesController controller;
  final Widget child;
  final double scale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_sync);
  }

  @override
  void didUpdateWidget(PressScale oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_sync);
      widget.controller.addListener(_sync);
      _sync();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_sync);
    super.dispose();
  }

  void _sync() {
    final pressed = widget.controller.value.contains(WidgetState.pressed);
    if (pressed != _pressed && mounted) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _pressed && !DjlMotion.reduced(context) ? widget.scale : 1,
    duration: DjlMotion.press,
    curve: DjlMotion.ease,
    child: widget.child,
  );
}
