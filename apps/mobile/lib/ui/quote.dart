/// The quote document at checkout: a held ticket whose face always stays
/// while its money area follows the quote's state (mobile.md 6.10).
library;

import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/material.dart';

import '../core/travel_icons.dart';
import 'documents.dart';
import 'glyph.dart';
import 'money.dart';
import 'notices.dart';
import 'tokens.dart';
import 'type.dart';

/// The states of a quote's money area.
enum QuoteState {
  /// The total is a skeleton labelled "Requesting final quote"; the offer's
  /// total is never shown as the quote.
  requesting,
  quoted,

  /// "New quote. The previous total was …" under the total.
  repriced,

  /// The total leaves; the expired sentence takes its place.
  expired,

  /// A Warning status card with the accepted online total.
  pending,

  /// A booking already holds this quote: price, terms and form leave.
  conflict,

  /// The offer or dates were refused.
  unavailable,
}

/// The quote document: the face (title, the room or fare line, a small
/// photo, the dated route, the zone line) and the money area for [state].
/// The title never breaks inside a word: from 130% text the photo moves
/// under it (PM decision 75).
///
/// It is a shell: checkout supplies the exact sentences and the slots (the
/// pay-now and pay-at-property rows, the deposit stamp, the tier block, the
/// generic [terms]). [QuoteDocument.face] draws the face alone, with
/// [footer] under it (a failure notice), for a quote that cannot be asked
/// for yet.
class QuoteDocument extends StatelessWidget {
  const QuoteDocument({
    required this.title,
    required this.state,
    this.subtitle,
    this.photo,
    this.route,
    this.zoneNote,
    this.total,
    this.totalLabel = 'Final total',
    this.requestingLabel = 'Requesting final quote',
    this.message,
    this.detail,
    this.rows = const [],
    this.expiresLabel = 'Quote expires',
    this.expires,
    this.tier,
    this.terms,
    this.statusChildren = const [],
    this.footer = const [],
    super.key,
  }) : faceOnly = false;

  /// The face alone, with no money area: before any quote can be asked for
  /// (signed out, a kind this build cannot show, a failed request). The
  /// [footer] follows the face inside the document.
  const QuoteDocument.face({
    required this.title,
    this.subtitle,
    this.photo,
    this.route,
    this.zoneNote,
    this.footer = const [],
    super.key,
  }) : faceOnly = true,
       state = QuoteState.quoted,
       total = null,
       totalLabel = 'Final total',
       requestingLabel = 'Requesting final quote',
       message = null,
       detail = null,
       rows = const [],
       expiresLabel = 'Quote expires',
       expires = null,
       tier = null,
       terms = null,
       statusChildren = const [];

  /// Whether the document is its face alone ([QuoteDocument.face]).
  final bool faceOnly;

  final String title;
  final String? subtitle;
  final ImageProvider? photo;
  final Widget? route;

  /// "Times shown in Toronto time".
  final String? zoneNote;
  final QuoteState state;
  final String? total;
  final String totalLabel;
  final String requestingLabel;

  /// The state's exact sentence (repriced, expired, pending, conflict,
  /// unavailable).
  final String? message;

  /// A second line (the pending reason).
  final String? detail;

  /// Rows above the double rule (pay now, pay at property, stay total).
  final List<Widget> rows;
  final String expiresLabel;

  /// "Wed, Dec 9, 2026 · 08:59 (Toronto time)".
  final String? expires;
  final Widget? tier;

  /// The quote's generic terms, under the tier (quoted, repriced and
  /// expired). Checkout leaves it out where the tier alone explains the fee
  /// (late, none, or a passed deadline).
  final Widget? terms;

  /// Inside a status card (the "Accepted online total" row).
  final List<Widget> statusChildren;

  /// Under the face and the money area, inside the document (a failure
  /// notice under a face-only document).
  final List<Widget> footer;

  /// The side of the square photo beside (or under) the title.
  static const thumbnail = 56.0;

  /// The head: the title and its subtitle, with the photo beside the title
  /// while every word of the title fits beside it. From 130% text, or when
  /// a word would have to break, the photo moves under the title block and
  /// the title takes the full width (PM decision 75).
  Widget _head(BuildContext context, DjlType t) {
    final style = t.geist(23, 760, height: 1.15, trackingEm: -.025);
    final block = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DocumentTitle(trCopy(context, title), style: style),
        if (subtitle case final subtitle?) ...[
          const SizedBox(height: 4),
          // "Lake View King · 1 guest": its units never split (PM decision
          // 93); read as the plain words.
          KeptText(
            trCopy(context, subtitle),
            semanticsLabel: trCopy(context, subtitle),
            style: t.geist(15, 450, color: t.secondary),
          ),
        ],
      ],
    );
    final photo = this.photo;
    if (photo == null) return block;
    final thumb = SizedBox(
      width: thumbnail,
      height: thumbnail,
      child: PhotoFrame(image: photo, radius: DjlRadius.row),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final beside =
            !djlStacks(context) &&
            WordFit.fits(
              title,
              WordFit.resolve(context, style),
              constraints.maxWidth - thumbnail - DjlSpace.sm,
              scaler: MediaQuery.textScalerOf(context),
              textDirection: Directionality.of(context),
            );
        if (beside) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: block),
              const SizedBox(width: DjlSpace.sm),
              thumb,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            block,
            const SizedBox(height: DjlSpace.sm),
            thumb,
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return DjlDocument(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _head(context, t),
          if (route != null) ...[const SizedBox(height: 18), route!],
          if (zoneNote != null) ...[
            const SizedBox(height: 10),
            Text(trCopy(context, zoneNote!), style: t.caption),
          ],
          if (!faceOnly) ...[
            const SizedBox(height: DjlSpace.md),
            ..._money(context, t),
          ],
          ...footer,
        ],
      ),
    );
  }

  /// The tier and the generic terms under it.
  List<Widget> _terms() => [
    if (tier != null) ...[const SizedBox(height: 10), tier!],
    if (terms != null) ...[const SizedBox(height: 10), terms!],
  ];

  List<Widget> _money(BuildContext context, DjlType t) {
    switch (state) {
      case QuoteState.requesting:
        return [
          ...rows,
          const SizedBox(height: 6),
          const DoubleRule(),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  trCopy(context, totalLabel),
                  style: t.geist(16, 680),
                ),
              ),
              Skeleton(
                label: requestingLabel,
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    SkeletonBlock(width: 140, height: 30, radius: 8),
                    SizedBox(height: 6),
                    SkeletonBlock(width: 90, height: 12, radius: 6),
                  ],
                ),
              ),
            ],
          ),
        ];
      case QuoteState.quoted:
      case QuoteState.repriced:
        return [
          ...rows,
          LedgerTotal(totalLabel, total ?? '', figure: t.figXL),
          if (state == QuoteState.repriced && message != null) ...[
            const SizedBox(height: 10),
            _Repriced(message!),
          ],
          if (expires != null) ...[
            const SizedBox(height: DjlSpace.md),
            StampRow(label: expiresLabel, value: expires!),
          ],
          ..._terms(),
        ];
      case QuoteState.expired:
        return [
          const DoubleRule(),
          const SizedBox(height: 14),
          if (message != null)
            StatusCard(message: message!, tone: DjlTone.warning),
          ..._terms(),
        ];
      case QuoteState.pending:
        return [
          StatusCard(
            message: message ?? '',
            detail: detail,
            tone: DjlTone.warning,
            children: statusChildren,
          ),
        ];
      case QuoteState.conflict:
      case QuoteState.unavailable:
        return [
          StatusCard(
            message: message ?? '',
            detail: detail,
            children: statusChildren,
          ),
        ];
    }
  }
}

class _Repriced extends StatelessWidget {
  const _Repriced(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final style = t.geist(14.5, 560, height: 1.35, color: DjlColor.warning);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: DjlColor.warningSurface,
          borderRadius: BorderRadius.circular(DjlRadius.control),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LineGlyph(
              TravelIcons.info,
              size: 17,
              line: style,
              color: DjlColor.warning,
              strokeWidth: 1.8,
            ),
            const SizedBox(width: 8),
            // "USD 360.00" moves to the next line whole, never leaving the
            // code at a line's end (PM decisions 124 and 134 (3)); read as
            // the exact sentence.
            Expanded(
              child: KeptText(
                trCopy(context, message),
                semanticsLabel: trCopy(context, message),
                style: style,
                binding: KeptBinding.money,
                plainWhenSafe: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
