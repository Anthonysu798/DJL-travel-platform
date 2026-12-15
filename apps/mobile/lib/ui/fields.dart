/// Form controls: the brand field, the field message, the consent row, the
/// choice group and the stepper.
library;

import 'package:djl_travel/core/feedback.dart';
import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/travel_icons.dart';
import 'documents.dart' show KeptText, WordFit, keepUnitsTogether;
import 'glyph.dart';
import 'layout.dart';
import 'pressable.dart';
import 'tokens.dart';
import 'type.dart';

/// The red inline message for one field: a decorative glyph and the exact
/// sentence, announced as "Error: …" in a polite live region.
class FieldMessage extends StatelessWidget {
  const FieldMessage(this.message, {this.iconKey, super.key});

  final String message;

  /// A key for the glyph (tests find the icon by it).
  final Key? iconKey;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final style = t.geist(14, 600, height: 1.35, color: DjlColor.error);
    return Semantics(
      container: true,
      liveRegion: true,
      label: trCopy(context, 'Error: $message'),
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LineGlyph(
            TravelIcons.error,
            iconKey: iconKey,
            size: 18,
            line: style,
            color: DjlColor.error,
          ),
          const SizedBox(width: 6),
          Expanded(child: Text(trCopy(context, message), style: style)),
        ],
      ),
    );
  }
}

/// Shows [message] under a field: it rises 4 pt and fades in over 200 ms and
/// leaves in 120 ms; under reduced motion it appears and leaves at once
/// (the cars and field tests pin a zero duration there). The text is in the
/// tree (and read) from the first frame.
class AnimatedFieldMessage extends StatelessWidget {
  const AnimatedFieldMessage(
    this.message, {
    this.builder,
    this.padding = const EdgeInsets.only(top: 6),
    super.key,
  });

  final String? message;

  /// Builds the message; defaults to [FieldMessage].
  final Widget Function(String message)? builder;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final reduce = DjlMotion.reduced(context);
    final message = this.message;
    return AnimatedSwitcher(
      duration: reduce ? Duration.zero : DjlMotion.errorIn,
      reverseDuration: reduce ? Duration.zero : DjlMotion.errorOut,
      switchInCurve: DjlMotion.ease,
      switchOutCurve: DjlMotion.exitEase,
      transitionBuilder: (child, animation) {
        final fade = FadeTransition(
          opacity: animation,
          alwaysIncludeSemantics: true,
          child: child,
        );
        if (reduce) return fade;
        return SizeTransition(
          sizeFactor: animation,
          axisAlignment: -1,
          child: AnimatedBuilder(
            animation: animation,
            builder: (context, child) => Transform.translate(
              offset: Offset(0, 4 * (1 - animation.value)),
              child: child,
            ),
            child: fade,
          ),
        );
      },
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topLeft,
        children: [...previous, ?current],
      ),
      child: message == null
          ? const SizedBox(key: ValueKey('no-error'), width: double.infinity)
          : Padding(
              key: ValueKey(message),
              padding: padding,
              child: (builder ?? (m) => FieldMessage(m))(message),
            ),
    );
  }
}

/// The brand text field: its label above (14 / 600), a 52 pt field with a
/// 14 radius and a real Control Border stroke, the helper under it.
///
/// States: rest; focused (Ink 1.5 stroke with a 4 pt ring); error (an Error
/// stroke and ring, the message replaces the helper); read-only (60%).
/// Built on [TextField]. The field is announced by its label, with the
/// helper as its hint ("As shown on the travel document"); the [suffix] (the
/// password visibility button) is its own control beside it, never merged
/// into the field. The placeholder wraps at large text instead of being
/// cut.
class BrandField extends StatefulWidget {
  const BrandField({
    required this.controller,
    required this.label,
    this.focusNode,
    this.helper,
    this.error,
    this.placeholder,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.readOnly = false,
    this.obscureText = false,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.suffix,
    this.privateInput = true,
    this.scrollPadding = const EdgeInsets.all(20),
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final FocusNode? focusNode;
  final String? helper;
  final String? error;
  final String? placeholder;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final bool readOnly;
  final bool obscureText;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;

  /// A trailing control inside the field (the password visibility button).
  final Widget? suffix;

  /// Turns off keyboard learning and autocorrect for personal details.
  final bool privateInput;

  /// Keeps the field clear of floating chrome (the price stub, the tab bar)
  /// when it scrolls into view.
  final EdgeInsets scrollPadding;

  @override
  State<BrandField> createState() => _BrandFieldState();
}

class _BrandFieldState extends State<BrandField> {
  FocusNode? _own;
  FocusNode get _focus => widget.focusNode ?? (_own ??= FocusNode());
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_sync);
  }

  @override
  void didUpdateWidget(BrandField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _own)?.removeListener(_sync);
      _focus.addListener(_sync);
      _sync();
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_sync);
    _own?.dispose();
    super.dispose();
  }

  void _sync() {
    if (mounted && _focused != _focus.hasFocus) {
      setState(() => _focused = _focus.hasFocus);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final error = widget.error;
    final invalid = error != null;
    const radius = BorderRadius.all(Radius.circular(DjlRadius.control));
    OutlineInputBorder stroke(Color color, double width) => OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: color, width: width),
    );
    final ring = invalid
        ? DjlColor.error.withValues(alpha: .14)
        : _focused
        ? DjlColor.ink.withValues(alpha: .10)
        : null;
    final field = AnimatedContainer(
      duration: DjlMotion.of(context, DjlMotion.fast),
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: ring == null
            ? const []
            : [BoxShadow(color: ring, spreadRadius: 4)],
      ),
      child: TextField(
        controller: widget.controller,
        focusNode: _focus,
        enabled: widget.enabled,
        readOnly: widget.readOnly,
        obscureText: widget.obscureText,
        keyboardType: widget.keyboardType,
        textInputAction: widget.textInputAction,
        textCapitalization: widget.textCapitalization,
        autofillHints: widget.autofillHints,
        autocorrect: !widget.privateInput,
        enableSuggestions: !widget.privateInput && !widget.obscureText,
        enableIMEPersonalizedLearning: !widget.privateInput,
        maxLength: widget.maxLength,
        maxLengthEnforcement: MaxLengthEnforcement.enforced,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        scrollPadding: widget.scrollPadding,
        style: t.geist(16.5, 450, height: 1.3),
        decoration: InputDecoration(
          hintText: trCopy(context, widget.placeholder),
          // A placeholder too long for the field at large text wraps.
          hintMaxLines: 3,
          counterText: '',
          filled: true,
          fillColor: DjlColor.paper,
          constraints: const BoxConstraints(minHeight: 52),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 15,
          ),
          suffixIcon: widget.suffix,
          enabledBorder: invalid
              ? stroke(DjlColor.error, 1.5)
              : stroke(DjlColor.control, 1),
          focusedBorder: invalid
              ? stroke(DjlColor.error, 1.5)
              : stroke(DjlColor.focus, 1.5),
          disabledBorder: stroke(djlHairline(context), 1),
        ),
      ),
    );
    final helper = widget.helper;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Opacity(
          opacity: widget.readOnly ? .6 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // The visible label is read as the field's own label (below),
              // so it is not a second node.
              ExcludeSemantics(
                child: Text(
                  trCopy(context, widget.label),
                  style: t.label.copyWith(
                    color: invalid ? DjlColor.error : DjlColor.ink,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // The label and the helper annotate the text field's own node;
              // the suffix stays a separate control inside the field.
              Semantics(
                label: trCopy(context, widget.label),
                hint: trCopy(
                  context,
                  invalid || helper == null ? null : helper,
                ),
                child: field,
              ),
            ],
          ),
        ),
        AnimatedFieldMessage(error, padding: const EdgeInsets.only(top: 8)),
        if (!invalid && helper != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            // Read as the field's hint; not a second node.
            child: ExcludeSemantics(
              child: Text(trCopy(context, helper), style: t.caption),
            ),
          ),
      ],
    );
  }
}

/// The consent row before a payment: the whole row toggles, and the amount
/// in the sentence is bold and tabular ("I accept the total of **USD
/// 486.00** and the booking terms.").
///
/// [tileKey] keys the [CheckboxListTile] itself (checkout's
/// `checkout-consent`), so a test can read the tile by key.
class ConsentRow extends StatelessWidget {
  const ConsentRow({
    required this.text,
    required this.value,
    required this.onChanged,
    this.emphasis,
    this.tileKey,
    super.key,
  });

  /// The key of the inner [CheckboxListTile].
  final Key? tileKey;

  /// The exact sentence.
  final String text;

  /// The part of [text] set bold (the amount).
  final String? emphasis;
  final bool value;

  /// Null disables the row (a payment in flight).
  final ValueChanged<bool>? onChanged;

  /// The checkbox's box in the tile (40 pt at the standard density).
  static const checkboxBox = 40.0;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final enabled = onChanged != null;
    final base = t.geist(
      15.5,
      450,
      height: 1.4,
      color: enabled ? DjlColor.ink : t.secondary,
    );
    final emphasis = this.emphasis;
    final at = emphasis == null ? -1 : text.indexOf(emphasis);
    // The sentence as written, or with its units bound ("USD 486.00" on
    // one line, PM decisions 93 and 124) where a line would split one.
    String bind(String part, bool bound) =>
        bound ? keepUnitsTogether(part, phrases: false) : part;
    final strong = t.geist(
      15.5,
      720,
      height: 1.4,
      color: enabled ? DjlColor.ink : t.secondary,
    );
    // [loose] leaves the amount's code and figure as two unbreakable pieces
    // that may take two lines, for an amount wider than its line.
    TextSpan span(bool bound, {bool loose = false}) => at < 0
        ? TextSpan(text: trCopy(context, bind(text, bound)), style: base)
        : TextSpan(
            style: base,
            children: [
              TextSpan(
                text: trCopy(context, bind(text.substring(0, at), bound)),
              ),
              TextSpan(
                text: trCopy(
                  context,
                  loose ? emphasis : bind(emphasis!, bound),
                ),
                style: strong,
              ),
              TextSpan(
                text: trCopy(
                  context,
                  bind(text.substring(at + emphasis!.length), bound),
                ),
              ),
            ],
          );
    // The checkbox sits level with the label's first line at every text
    // size (PM decision 97), never centred on a wrapped label: the tile
    // tops both, and the label drops by the difference between the
    // checkbox's box and its first line.
    final line = LineGlyph.lineHeight(context, base);
    return CheckboxListTile(
      key: tileKey,
      value: value,
      onChanged: onChanged == null
          ? null
          : (checked) {
              TravelFeedback.selectionClick();
              onChanged!(checked ?? false);
            },
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      visualDensity: VisualDensity.standard,
      titleAlignment: ListTileTitleAlignment.top,
      title: Padding(
        padding: EdgeInsets.only(top: math.max(0, (checkboxBox - line) / 2)),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final scaler = MediaQuery.textScalerOf(context);
            final direction = Directionality.of(context);
            final plain = span(false);
            final safe =
                !constraints.hasBoundedWidth ||
                KeptText.keepsRules(
                  TextSpan(
                    style: WordFit.resolve(context, base),
                    children: [plain],
                  ),
                  span(true).toPlainText(),
                  constraints.maxWidth,
                  scaler: scaler,
                  textDirection: direction,
                );
            // Read with the exact characters of the drawn words: never the
            // no-break space that binds a unit (PM decisions 112, 130 (8)).
            if (safe) {
              return Text.rich(plain, semanticsLabel: trCopy(context, text));
            }
            // The amount is set as the receipt sets money (PM decision 132
            // (2)): bound on one line while it fits one; wider than its
            // line ("USD 62,200.00" at AX5 on a 375 pt iPhone), its code
            // and its figure take a line each, never breaking inside
            // either; and a figure wider than the line on its own sets the
            // sentence just small enough for it to fit.
            final heavy = WordFit.resolve(context, strong);
            final loose =
                emphasis != null &&
                !WordFit.fits(
                  bind(emphasis, true),
                  heavy,
                  constraints.maxWidth,
                  scaler: scaler,
                  textDirection: direction,
                );
            return Text.rich(
              span(true, loose: loose),
              textScaler: loose
                  ? WordFit.scalerFor(
                      emphasis,
                      heavy,
                      constraints.maxWidth,
                      scaler: scaler,
                      textDirection: direction,
                    )
                  : null,
              semanticsLabel: trCopy(context, text),
            );
          },
        ),
      ),
    );
  }
}

/// One option of a [ChoiceGroup].
@immutable
class ChoiceOption<T> {
  const ChoiceOption(
    this.value,
    this.label, {
    this.detail,
    this.enabled = true,
  });

  final T value;
  final String label;
  final String? detail;
  final bool enabled;
}

/// A single-choice list (payment, cabin, driver age, sort): on iOS a
/// trailing Ink disc with a white check, on Android an Ink radio; the
/// selected row sits on the stub tone. Each row is announced with its checked state within the group.
/// A row's label never breaks inside a word ([FitText], PM decision 109).
///
/// [segmented] draws it as a segmented switch whose labels no longer fit
/// side by side ("One way" / "Round trip" at large text): full-width 14
/// radius rows in a Desk tray, the chosen one Lemon ([StackedSegments]).
class ChoiceGroup<T> extends StatelessWidget {
  const ChoiceGroup({
    required this.options,
    required this.value,
    required this.onChanged,
    this.label,
    this.segmented = false,
    super.key,
  });

  /// Stacked segments instead of a list.
  final bool segmented;

  final List<ChoiceOption<T>> options;
  final T? value;

  /// Null disables every row (a search or payment in flight).
  final ValueChanged<T>? onChanged;

  /// The group's spoken name ("Mock payment method").
  final String? label;

  @override
  Widget build(BuildContext context) {
    if (segmented) {
      return Semantics(
        container: true,
        label: trCopy(context, label),
        child: StackedSegments<T>(
          segments: [
            for (final option in options) Segment(option.value, option.label),
          ],
          value: value,
          onChanged: onChanged,
          exclusive: true,
        ),
      );
    }
    final t = DjlType.of(context);
    final ios = switch (Theme.of(context).platform) {
      TargetPlatform.iOS || TargetPlatform.macOS => true,
      _ => false,
    };
    Widget row(ChoiceOption<T> option) {
      final on = option.value == value;
      final enabled = onChanged != null && option.enabled;
      final fg = enabled ? DjlColor.ink : t.secondary;
      void pick() {
        if (!enabled || on) return;
        TravelFeedback.selectionClick();
        onChanged!(option.value);
      }

      final text = Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FitText(
              trCopy(context, option.label),
              style: t.geist(16, on ? 620 : 500, height: 1.3, color: fg),
            ),
            if (option.detail != null)
              Text(trCopy(context, option.detail!), style: t.caption),
          ],
        ),
      );
      // iOS: the selected row carries an Ink disc with a white check (the
      // comp); the slot is kept on every row so labels never move.
      final mark = TravelIcons.glyphSize(context, 24);
      final indicator = ios
          ? SizedBox.square(
              dimension: mark,
              child: on
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: enabled ? DjlColor.ink : t.secondary,
                      ),
                      child: Center(
                        child: TravelIcon(
                          TravelIcons.check,
                          size: mark * .62,
                          color: DjlColor.onInk,
                          strokeWidth: 2.4,
                        ),
                      ),
                    )
                  : null,
            )
          : ExcludeSemantics(
              child: Radio<T>(value: option.value, enabled: enabled),
            );
      return Semantics(
        container: true,
        inMutuallyExclusiveGroup: true,
        checked: on,
        enabled: enabled,
        button: true,
        label: trCopy(
          context,
          option.detail == null
              ? option.label
              : '${option.label}, ${option.detail}',
        ),
        excludeSemantics: true,
        onTap: enabled ? pick : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? pick : null,
          child: AnimatedContainer(
            duration: DjlMotion.of(context, DjlMotion.fast),
            constraints: BoxConstraints(
              minHeight: DjlSpace.target(context) + 8,
            ),
            padding: EdgeInsetsDirectional.fromSTEB(ios ? 16 : 4, 8, 16, 8),
            decoration: BoxDecoration(
              color: on ? DjlColor.stub : DjlColor.paper,
              borderRadius: BorderRadius.circular(DjlRadius.row),
            ),
            child: Row(
              children: ios
                  ? [text, const SizedBox(width: 12), indicator]
                  : [indicator, const SizedBox(width: 4), text],
            ),
          ),
        ),
      );
    }

    final rows = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) _RowRule(indent: ios ? 16 : 52),
          row(options[i]),
        ],
      ],
    );
    final group = Container(
      padding: const EdgeInsets.all(DjlSpace.xs),
      decoration: BoxDecoration(
        color: DjlColor.paper,
        borderRadius: BorderRadius.circular(DjlRadius.inner),
        boxShadow: DjlShadow.rest,
      ),
      child: ios
          ? rows
          : RadioGroup<T>(
              groupValue: value,
              onChanged: (choice) {
                if (choice != null && onChanged != null) onChanged!(choice);
              },
              child: rows,
            ),
    );
    return Semantics(
      container: true,
      label: trCopy(context, label),
      child: group,
    );
  }
}

/// The 1 px rule between choice rows.
class _RowRule extends StatelessWidget {
  const _RowRule({this.indent = 0});

  final double indent;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.only(start: indent),
    child: SizedBox(
      height: 1,
      width: double.infinity,
      child: ColoredBox(color: djlHairline(context)),
    ),
  );
}

/// A counter with round 44 pt minus and plus buttons and a tabular count.
/// Screen readers get one adjustable node ("Guests, 1 guest" with increase
/// and decrease actions); the visible buttons are excluded so nothing is
/// read twice. The bounds disable their button. The round buttons take
/// keyboard focus (a focus ring; Enter and Space press them).
class DjlStepper extends StatelessWidget {
  const DjlStepper({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.describe,
    super.key,
  });

  final String label;
  final int value;
  final int min;
  final int max;

  /// Null locks the stepper (a search in flight).
  final ValueChanged<int>? onChanged;

  /// The spoken and shown value ("1 guest", "2 guests").
  final String Function(int value) describe;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final canLower = onChanged != null && value > min;
    final canRaise = onChanged != null && value < max;
    void set(int next) {
      TravelFeedback.selectionClick();
      onChanged!(next);
    }

    Widget button(
      TravelIconData icon,
      String name,
      bool enabled,
      VoidCallback onTap,
    ) => _RoundButton(icon: icon, label: name, onTap: enabled ? onTap : null);
    return Semantics(
      container: true,
      label: trCopy(context, label),
      value: trCopy(context, describe(value)),
      increasedValue: trCopy(context, canRaise ? describe(value + 1) : null),
      decreasedValue: trCopy(context, canLower ? describe(value - 1) : null),
      onIncrease: canRaise ? () => set(value + 1) : null,
      onDecrease: canLower ? () => set(value - 1) : null,
      child: ExcludeSemantics(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // "Passengers" is set smaller rather than broken beside
                  // the buttons (PM decision 109).
                  FitText(
                    trCopy(context, label),
                    style: t.geist(16, 600, height: 1.3),
                  ),
                  // "1 passenger", "2 guests": a count and its noun on
                  // one line (PM decisions 93 and 124).
                  KeptText(
                    trCopy(context, describe(value)),
                    style: t.caption,
                    plainWhenSafe: true,
                  ),
                ],
              ),
            ),
            button(
              TravelIcons.minus,
              'Decrease $label',
              canLower,
              () => set(value - 1),
            ),
            SizedBox(
              width: 44,
              child: Text(
                trCopy(context, '$value'),
                textAlign: TextAlign.center,
                style: t.geist(19, 680, height: 1.2),
              ),
            ),
            button(
              TravelIcons.plus,
              'Increase $label',
              canRaise,
              () => set(value + 1),
            ),
          ],
        ),
      ),
    );
  }
}

/// A round 44 pt (48 dp) minus or plus. It takes keyboard focus (a focus
/// ring, Enter and Space press it) even though the stepper reads as one
/// adjustable node: its own semantics are excluded by [DjlStepper].
class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.label, this.onTap});

  final TravelIconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final size = DjlSpace.target(context);
    return Pressable(
      onTap: onTap,
      semanticLabel: trCopy(context, label),
      minSize: size,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: DjlColor.paper,
          border: Border.all(
            color: enabled ? DjlColor.control : djlHairline(context),
          ),
        ),
        alignment: Alignment.center,
        child: TravelIcon(
          icon,
          size: 18,
          color: enabled ? DjlColor.ink : DjlColor.control,
          strokeWidth: 2,
        ),
      ),
    );
  }
}
