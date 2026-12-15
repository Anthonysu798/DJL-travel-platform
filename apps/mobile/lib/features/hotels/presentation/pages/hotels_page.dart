import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/app_router.dart';
import '../../../../core/app_services.dart';
import '../../../../core/clock.dart';
import '../../../../core/travel_api.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/widgets/retry_wait.dart';
import '../../../../shared/widgets/travel_widgets.dart';
import '../../../../ui/ui.dart';
import '../../data/hotels_repository.dart';
import '../widgets/hotel_kind_view.dart';
import 'hotel_pickers.dart';
import 'hotel_search_controller.dart';

export 'hotel_search_controller.dart'
    show
        DestinationSuggestion,
        HotelSearchController,
        daysBetween,
        guestsLabel,
        nightsLabel,
        stayTotal;

/// The hotel search ticket shown alone (a test, a deep link): Explore hosts
/// the [HotelSearchForm] itself, over the cove. "Search hotels" pushes the
/// stays it answers as their own route (`HotelResultsRoute`,
/// docs/design/mobile.md 3.2); a refused field or a failed search stays on
/// the ticket.
///
/// The search lives in [controller], which Explore owns; shown alone the
/// page keeps its own.
class HotelsPage extends StatefulWidget {
  const HotelsPage({
    required this.repository,
    this.clock = systemClock,
    this.controller,
    super.key,
  });
  final HotelsRepository repository;
  final Clock clock;
  final HotelSearchController? controller;

  @override
  State<HotelsPage> createState() => _HotelsPageState();
}

class _HotelsPageState extends State<HotelsPage> {
  late final HotelSearchController? _owned = widget.controller == null
      ? HotelSearchController(
          repository: widget.repository,
          clock: widget.clock,
        )
      : null;

  HotelSearchController get _search => widget.controller ?? _owned!;

  @override
  void dispose() {
    _owned?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TravelScroll(
      children: [
        HotelSearchForm(
          search: _search,
          onListed: () =>
              AppNavigator.push(context, HotelResultsRoute(_search)),
        ),
      ],
    );
  }
}

/// The hotel search form (docs/design/mobile.md 6.4, Explore C): "Find a
/// stay", then full-width rows: the Destination, the stay dates on one line
/// with their nights between them, and Guests; then the full-width Ink
/// "Search hotels". Each row opens its own picker (6.5). Explore shows it
/// (with "Find a stay" on the cove above its tabs), and so does the
/// results' search sheet, both on the same [search].
///
/// States: filled; empty (the Lemon dot beside Destination); invalid (the
/// refused cells ringed in Error and one Error Surface line under the ticket
/// with the exact FieldRules sentence; focus moves to the first refused
/// cell; Search is never disabled for it); locked while a search runs (the
/// cells ignore taps, the action reads "Searching hotels" with its
/// progress); a failed search's notice under the ticket; Retry-After ("Too
/// many attempts." under the ticket, the action disabled and the countdown
/// under it).
///
/// On Explore ([onSent]) a search that passes the ticket's checks opens its
/// results at once, and every answer shows there (PM decision 121): the
/// ticket keeps "Searching hotels" until the results cover it, shows no
/// failure of its own, and keeps a running Retry-After on its action.
class HotelSearchForm extends StatefulWidget {
  const HotelSearchForm({
    required this.search,
    this.onListed,
    this.onSent,
    super.key,
  });

  final HotelSearchController search;

  /// A new search answered with stays: the sheet over the results closes
  /// over them (and a ticket shown alone pushes them).
  final VoidCallback? onListed;

  /// A new search was sent: Explore opens its results at once (PM decision
  /// 121). With it, [onListed] is not called.
  final VoidCallback? onSent;

  @override
  State<HotelSearchForm> createState() => _HotelSearchFormState();
}

class _HotelSearchFormState extends State<HotelSearchForm> {
  // The cells keep these nodes for as long as the ticket lives (never keyed
  // by their value), so focus stays on a cell across a choice (PM decision
  // 71) and a picker hands focus back to the cell that opened it.
  final _destinationFocus = FocusNode();
  final _datesFocus = FocusNode();
  final _guestsFocus = FocusNode();

  Map<String, FocusNode> get _focus => {
    'destination': _destinationFocus,
    'dates': _datesFocus,
  };

  @override
  void dispose() {
    _destinationFocus.dispose();
    _datesFocus.dispose();
    _guestsFocus.dispose();
    super.dispose();
  }

  final _ticketKey = GlobalKey();

  Future<void> _submit() async {
    final search = widget.search;
    final onSent = widget.onSent;
    final sending = search.search(focus: _focus);
    // Sent (the ticket's checks passed): the results open now.
    if (onSent != null && search.searching) onSent();
    final listed = await sending;
    if (!mounted) return;
    if (listed && onSent == null) {
      widget.onListed?.call();
    }
    // A refusal's line under the ticket scrolls itself into view above the
    // floating section bar and is announced (SearchTicket, mobile.md 7.3,
    // PM decision 132 (10)).
  }

  @override
  Widget build(BuildContext context) {
    final search = widget.search;
    return ListenableBuilder(
      listenable: Listenable.merge([search, search.errors, search.retry]),
      builder: (context, _) {
        final t = DjlType.of(context);
        final destination = search.destination.text.trim();
        final destinationError = search.errors['destination'];
        final datesError = search.errors['dates'];
        // On Explore the results show every answer; the ticket shows none.
        final message = widget.onSent == null ? search.message : null;
        final offline =
            search.failure is TravelFailure &&
            (search.failure! as TravelFailure).code == 'offline';
        // The results opening over Explore: the ticket stays as it was sent
        // until they cover it (PM decision 121).
        final opening = search.opening;
        final busy = (search.searching && !search.refining) || opening;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SearchTicket(
              key: _ticketKey,
              landmark: hotelLandmark,
              namesRoute: true,
              locked: search.searching || opening,
              // One line names what is missing: the first refused cell's
              // sentence, in entry order; each refused cell reads its own.
              error: destinationError ?? datesError,
              face: [
                TicketCell(
                  label: 'Destination',
                  value: destination.isEmpty ? null : destination,
                  placeholder: 'City, area or property name',
                  icon: TravelIcons.location,
                  next: destination.isEmpty,
                  error: destinationError,
                  focusNode: _destinationFocus,
                  valueStyle: t.geist(24, 760, height: 1.12, trackingEm: -.03),
                  onTap: () => showDestinationPicker(context, search),
                ),
                const TicketSeam(),
                _StayDates(
                  search: search,
                  error: datesError,
                  focusNode: _datesFocus,
                ),
              ],
              stubLead: TicketCell(
                label: 'Guests',
                value: guestsLabel(search.guests),
                icon: TravelIcons.guests,
                focusNode: _guestsFocus,
                onTap: () => showGuestsPicker(context, search),
              ),
              // A filter re-search keeps the label: the longer "Searching"
              // text can wrap at large text sizes, and the taller button
              // would push the chip the traveler just tapped down the
              // screen (PM decision 46). "Updating results" on the list says
              // what is happening then. The action ends the form at its
              // full width ([SearchTicket]).
              action: DjlPill(
                busy ? hotelSearchingLabel : hotelSearchLabel,
                icon: TravelIcons.search,
                large: true,
                expand: true,
                busy: busy,
                onPressed: search.searching || opening || search.retry.waiting
                    ? null
                    : _submit,
              ),
              // The reason Search is paused shows under it whenever a
              // Retry-After wait holds it, a failed filter re-search's too
              // (PM decisions 121 and 129 (5)): back on Explore the action
              // is never held without its countdown. Nothing joins it while
              // the results open over the ticket.
              footer: opening ? null : RetryWait(search.retry),
            ),
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(top: DjlSpace.sm),
                child: InlineNotice(
                  message,
                  tone: offline ? DjlTone.warning : DjlTone.error,
                  icon: offline ? TravelIcons.offline : null,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The hotel form's landmark, at its head or on Explore's cove.
const hotelLandmark = 'Find a stay';

/// The hotel ticket action's label at rest.
const hotelSearchLabel = 'Search hotels';

/// The hotel ticket action's label while a new search from it runs (the
/// wording every ticket uses, PM decision 121).
const hotelSearchingLabel = 'Searching hotels';

/// The ticket's stay dates: Check-in and Check-out with their years under
/// them and the nights between, on one line; from 130% text the anchors
/// stack with the nights between them. Each date is its own cell ("Check-in
/// · Sat, Feb 6, 2027") opening the dates sheet at its end; a dates refusal
/// rings both.
///
/// On the line each end keeps its date on one line (PM decision 125): the
/// halves are equal while each end fits its half; a longer end ("Mon, Jan
/// 11") takes the room it needs, with the nights centred between the two;
/// and where two long dates are still too wide ("Wed, Sep 22" to "Wed, Sep
/// 29" on a 402 pt phone) both are set a step smaller alike, down to the
/// body size at 100% text at most.
class _StayDates extends StatelessWidget {
  const _StayDates({
    required this.search,
    required this.error,
    required this.focusNode,
  });

  final HotelSearchController search;
  final String? error;
  final FocusNode focusNode;

  /// The size the cells set their dates at, before the reader's scale.
  static const _valueSize = 20.0;

  @override
  Widget build(BuildContext context) {
    final stacked = djlStacks(context);
    final nights = search.nights;
    TicketCell cell({required bool checkOut, TextScaler? scaler}) {
      final day = checkOut ? search.checkOut : search.checkIn;
      return TicketCell(
        label: checkOut ? 'Check-out' : 'Check-in',
        value: shortDay(day),
        detail: '${day.year}',
        spokenValue: humanDay(day),
        error: error,
        end: checkOut && !stacked,
        focusNode: checkOut ? null : focusNode,
        valueScaler: scaler,
        onTap: () => showStayDatesPicker(context, search, checkOut: checkOut),
      );
    }

    final tag = nights > 0 ? RouteTag(nightsLabel(nights)) : null;
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cell(checkOut: false),
          if (tag != null)
            Padding(padding: const EdgeInsets.fromLTRB(6, 4, 6, 4), child: tag),
          cell(checkOut: true),
        ],
      );
    }
    double natural({required bool checkOut, TextScaler? scaler}) {
      final day = checkOut ? search.checkOut : search.checkIn;
      return TicketCell.naturalWidth(
        context,
        label: checkOut ? 'Check-out' : 'Check-in',
        value: shortDay(day),
        detail: '${day.year}',
        valueScaler: scaler,
      );
    }

    Widget halves() => Row(
      children: [
        Expanded(child: cell(checkOut: false)),
        ?tag,
        Expanded(child: cell(checkOut: true)),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final tagWidth = tag == null ? 0.0 : _tagWidth(context, tag.text);
        final half = (width - tagWidth) / 2;
        if (natural(checkOut: false) <= half &&
            natural(checkOut: true) <= half) {
          return halves();
        }
        // Each end at its own width, the nights centred between them; where
        // even that is too wide, both dates a step smaller alike, never
        // below the body size at 100% text (WordFit.floorSize).
        final reader = MediaQuery.textScalerOf(context).scale(_valueSize);
        final floor = math.min(WordFit.floorSize, reader) / reader;
        for (var scale = 1.0; scale >= floor; scale -= .02) {
          final scaler = scale == 1.0
              ? null
              : TextScaler.linear(reader * scale / _valueSize);
          final checkIn = natural(checkOut: false, scaler: scaler);
          final checkOut = natural(checkOut: true, scaler: scaler);
          if (checkIn + tagWidth + checkOut > width) continue;
          return Row(
            children: [
              SizedBox(
                width: checkIn,
                child: cell(checkOut: false, scaler: scaler),
              ),
              Expanded(child: Center(child: tag)),
              SizedBox(
                width: checkOut,
                child: cell(checkOut: true, scaler: scaler),
              ),
            ],
          );
        }
        return halves();
      },
    );
  }

  /// The nights capsule's width at the reader's text size.
  static double _tagWidth(BuildContext context, String text) {
    final painter = TextPainter(
      text: TextSpan(
        text: trCopy(context, text),
        style: RouteTag.textStyle(DjlType.of(context)),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width + RouteTag.padding.horizontal;
    painter.dispose();
    return width.ceilToDouble();
  }
}

/// A stay in the results (mobile.md 6.6): the photo, the name and place,
/// the room and dates, the tier sentence the detail shows (PM decision 61,
/// item 5) in its tone, and the money stub ("Stay total · 2 nights", the
/// nightly price, an amber due-at-property line, the total). The whole card
/// is one button named "View room: …" that carries every visible field.
///
/// With [heroTag] ([stayPhotoHeroTag]) the photograph flies to the stay's
/// detail, which shows it under the same tag (mobile.md 4.6).
class HotelResult extends StatelessWidget {
  const HotelResult({
    required this.offer,
    required this.onTap,
    this.heroTag,
    super.key,
  });
  final Offer offer;
  final VoidCallback onTap;

  /// The tag the photograph shares with the stay's detail page.
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final details = offer.details;
    final nights = details['nights'];
    final checkIn = DateTime.tryParse('${details['checkIn']}');
    final checkOut = DateTime.tryParse('${details['checkOut']}');
    final room = details['room'] as String?;
    final dates = checkIn != null && checkOut != null
        ? dayRange(checkIn, checkOut)
        : null;
    final roomLine = [?room, ?dates].join(' · ');
    final tier = hotelTierLine(offer, nowIn(context));
    final total = money(stayTotal(offer), offer.currency);
    final stubLabel = nights is int
        ? 'Stay total · ${nightsLabel(nights)}'
        : 'Stay total';
    final unit = '${money(offer.unitMinor, offer.currency)} a night';
    final due = offer.propertyFeeMinor > 0
        ? '${money(offer.propertyFeeMinor, offer.currency)} due at property'
        : null;
    final asset = propertyPhotoAsset(offer) ?? _cityPhoto(offer.subtitle);
    final label = [
      'View room: ${offer.title}',
      offer.subtitle,
      ?room,
      if (dates != null) dates.replaceAll(' – ', ' to '),
      if (tier != null) tier.text,
      unit,
      ?due,
      'stay total $total',
    ].join(', ');
    return StayStubCard(
      photo: asset == null ? null : AssetImage(asset),
      name: offer.title,
      place: offer.subtitle,
      roomLine: roomLine,
      tierLine: tier?.text,
      tier: tier?.tone,
      stubLabel: stubLabel,
      unitLine: unit,
      dueAtProperty: due,
      total: total,
      semanticLabel: trCopy(context, label),
      onTap: onTap,
      heroTag: heroTag,
    );
  }
}

/// The bundled full-size city photograph for a stay that has no photo of
/// its own, by the city its place line names; null for any other city.
String? _cityPhoto(String subtitle) {
  final city = subtitle.split(',').first.trim().toLowerCase();
  const photos = {
    'toronto': 'toronto',
    'vancouver': 'vancouver',
    'london': 'london',
    'paris': 'paris',
    'new york': 'new-york',
    'tokyo': 'tokyo',
  };
  final name = photos[city];
  return name == null ? null : 'assets/images/destinations/$name.webp';
}
