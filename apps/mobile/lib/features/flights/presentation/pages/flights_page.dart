import 'package:djl_travel/core/i18n.dart';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;

import '../../../../core/app_router.dart';
import '../../../../core/app_config.dart';
import '../../../../core/clock.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/widgets/field_error.dart';
import '../../../../shared/widgets/retry_wait.dart';
import '../../../../shared/widgets/travel_widgets.dart';
import '../../../../ui/ui.dart';
import '../../data/flights_repository.dart';
import '../widgets/fare_view.dart';
import '../widgets/flight_sheets.dart';
import 'airport_picker_page.dart';
import 'flight_search_controller.dart';

export '../widgets/fare_view.dart' show RouteBoard;
export 'flight_search_controller.dart' show FlightSearchController;

/// The flight search ticket on Explore. "Search flights" pushes the fares it
/// answers as their own route (`FlightResultsRoute`, docs/design/mobile.md
/// 3.2); a refused field or a failed search stays here, under the cell or
/// the ticket.
///
/// The search lives in [controller], which Explore owns; shown alone (a test,
/// a deep link) the page keeps its own.
class FlightsPage extends StatefulWidget {
  const FlightsPage({
    required this.repository,
    this.clock = systemClock,
    this.controller,
    super.key,
  });
  final FlightsRepository repository;
  final Clock clock;
  final FlightSearchController? controller;

  @override
  State<FlightsPage> createState() => _FlightsPageState();
}

class _FlightsPageState extends State<FlightsPage> {
  late final FlightSearchController? _owned = widget.controller == null
      ? FlightSearchController(
          repository: widget.repository,
          clock: widget.clock,
        )
      : null;

  FlightSearchController get _search => widget.controller ?? _owned!;

  @override
  void dispose() {
    _owned?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TravelScroll(
      children: [
        FlightSearchForm(
          search: _search,
          onListed: () =>
              AppNavigator.push(context, FlightResultsRoute(_search)),
        ),
      ],
    );
  }
}

/// The flight form ("Find a flight", mobile.md 6.8, Explore C): the trip
/// type; then full-width rows: the route head (From and To codes at 40 / 760
/// with their airports, joined by the route line with the Lemon plane disc)
/// and the swap button on the seam under it; Depart and Return, or "Add
/// return" on a one-way trip; the passengers and cabin; then the full-width
/// Ink "Search flights", the Retry-After wait under it.
///
/// Each cell opens its own picker. A refused field shows its exact sentence
/// under its cell, which is marked invalid and takes focus; a failed search
/// shows its message under the ticket. While a search runs the ticket is
/// locked: its cells take no taps and the action reads "Searching flights"
/// with its progress, as the hotel and car tickets do (PM decision 121).
///
/// Explore shows it, and so does the results' search sheet, both on the
/// same [search]. Its controls are never keyed by their value, so focus
/// stays on a control whose value changes (PM decision 71). On Explore
/// ([onSent]) a search that passes the ticket's checks opens its results at
/// once and every answer shows there: the ticket keeps "Searching flights"
/// until the results cover it, shows no failure of its own, and keeps a
/// running Retry-After on its action.
class FlightSearchForm extends StatefulWidget {
  const FlightSearchForm({
    required this.search,
    this.onListed,
    this.onSent,
    super.key,
  });

  final FlightSearchController search;

  /// A new search answered with fares: the sheet over the results closes
  /// over them (and a ticket shown alone pushes them).
  final VoidCallback? onListed;

  /// A new search was sent: Explore opens its results at once (PM decision
  /// 121). With it, [onListed] is not called.
  final VoidCallback? onSent;

  @override
  State<FlightSearchForm> createState() => _FlightSearchFormState();
}

class _FlightSearchFormState extends State<FlightSearchForm> {
  final _destinationFocus = FocusNode();
  final _datesFocus = FocusNode();

  /// The swap glyph's turns: half a turn per swap.
  double _swapTurns = 0;

  Map<String, FocusNode> get _focus => {
    'destination': _destinationFocus,
    'dates': _datesFocus,
  };

  @override
  void dispose() {
    _destinationFocus.dispose();
    _datesFocus.dispose();
    super.dispose();
  }

  Future<void> _airport(bool outbound) async {
    final search = widget.search;
    final repository = search.repository;
    if (providerSandbox && repository is ApiFlightsRepository) {
      await repository.loadDirectory();
      if (!mounted) return;
    }
    // The other end of the trip stays listed, disabled (PM decision 88).
    final other = outbound ? search.destination : search.origin;
    final selected = await AppNavigator.push(
      context,
      AirportPickerRoute(
        title: outbound
            ? AirportPickerPage.departureTitle
            : AirportPickerPage.arrivalTitle,
        airports: search.repository.airports,
        unavailable: other.isEmpty
            ? null
            : (
                code: other,
                reason: outbound ? 'Your arrival' : 'Your departure',
              ),
      ),
    );
    if (!mounted || selected == null) return;
    search.chooseAirport(outbound: outbound, code: selected);
    // A departure chosen while the arrival is still empty asks for the
    // arrival next (mobile.md 6.8).
    if (outbound && search.destination.isEmpty) await _airport(false);
  }

  void _swap() {
    setState(() => _swapTurns += .5);
    widget.search.swapAirports();
  }

  Future<void> _submit() async {
    final search = widget.search;
    final onSent = widget.onSent;
    final sending = search.search(focus: _focus);
    // Sent (the ticket's checks passed): the results open now.
    if (onSent != null && search.searching) onSent();
    final listed = await sending;
    if (listed && onSent == null && mounted) widget.onListed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final search = widget.search;
    return ListenableBuilder(
      listenable: Listenable.merge([search, search.errors, search.retry]),
      builder: (context, _) => _ticket(context),
    );
  }

  Widget _ticket(BuildContext context) {
    final search = widget.search;
    // The results opening over Explore: the ticket stays as it was sent
    // until they cover it (PM decision 121).
    final opening = search.opening;
    final locked = search.searching || opening;
    final busy = (search.searching && !search.refining) || opening;
    // On Explore the results show every answer; the ticket shows none.
    final message = widget.onSent == null ? search.message : null;
    if (HomeSearchTheme.of(context)) {
      Widget airport(bool from) {
        final code = from ? search.origin : search.destination;
        final airport = search.repository.airports
            .where((a) => a.code == code)
            .firstOrNull;
        final name =
            airport?.city ??
            airport?.name.replaceFirst(
              RegExp(r' (International )?Airport$'),
              '',
            );
        final label = from ? 'From' : 'To';
        return CompactField(
          code.isEmpty
              ? trCopy(context, from ? 'Where from?' : 'Where to?')
              : name == null
              ? code
              : '$code · $name',
          caption: label,
          narrow: name == null || name.isEmpty || code.isEmpty
              ? null
              : (caption: '${trCopy(context, label)} · $code', value: name),
          spoken: airport == null
              ? (code.isEmpty ? null : '${trCopy(context, label)}, $code')
              : '${trCopy(context, label)}, $code, ${airport.name}',
          icon: from || djlStacks(context) ? TravelIcons.flight : null,
          focus: from ? null : _destinationFocus,
          onTap: locked ? null : () => _airport(from),
        );
      }

      final round = search.roundTrip;
      final back = CompactField(
        round
            ? trCopy(context, shortDay(search.returnDate))
            : trCopy(context, 'Add return'),
        caption: round ? 'Return' : 'One way',
        inset: !round,
        icon: djlStacks(context) ? TravelIcons.calendar : null,
        spoken: round
            ? '${trCopy(context, "Return")}, ${trCopy(context, humanDay(search.returnDate))}'
            : null,
        onTap: locked
            ? null
            : () => showFlightDatesSheet(
                context,
                search,
                end: FlightDateEnd.ret,
                addReturn: !round,
              ),
      );
      return CompactSearch(
        location: CompactSearch.pair(
          context,
          airport(true),
          airport(false),
          between: IconButton(
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            tooltip: trCopy(context, 'Swap departure and arrival airports'),
            onPressed: locked ? null : _swap,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            icon: AnimatedRotation(
              turns: _swapTurns,
              duration: DjlMotion.of(context, DjlMotion.status),
              child: const TravelIcon(TravelIcons.swap, size: 19),
            ),
          ),
        ),
        dates: CompactSearch.pair(
          context,
          CompactField(
            trCopy(context, shortDay(search.depart)),
            caption: 'Depart',
            icon: TravelIcons.calendar,
            focus: _datesFocus,
            spoken:
                '${trCopy(context, "Depart")}, ${trCopy(context, humanDay(search.depart))}',
            onTap: locked ? null : () => showFlightDatesSheet(context, search),
          ),
          round
              ? Row(
                  children: [
                    const SizedBox(width: 10),
                    Expanded(child: back),
                    IconButton(
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      tooltip: trCopy(context, 'One way'),
                      onPressed: locked
                          ? null
                          : () => search.setRoundTrip(false),
                      constraints: const BoxConstraints.tightFor(
                        width: 44,
                        height: 44,
                      ),
                      padding: EdgeInsets.zero,
                      icon: const TravelIcon(TravelIcons.close, size: 16),
                    ),
                  ],
                )
              : back,
        ),
        party: CompactField(
          '${trCopy(context, FlightSearchController.passengersLabel(search.passengers))} • ${trCopy(context, search.cabin)}',
          icon: TravelIcons.guests,
          chevron: true,
          onTap: locked ? null : () => showFlightPartySheet(context, search),
        ),
        label: busy ? flightSearchingLabel : flightSearchLabel,
        busy: busy,
        onSubmit: locked || search.retry.waiting ? null : _submit,
        error:
            search.errors['destination'] ?? search.errors['dates'] ?? message,
        footer: opening ? null : RetryWait(search.retry),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchTicket(
          landmark: flightLandmark,
          locked: locked,
          face: [
            _TripType(
              roundTrip: search.roundTrip,
              onChanged: locked ? null : search.setRoundTrip,
            ),
            const SizedBox(height: DjlSpace.md),
            _RouteCells(
              search: search,
              locked: locked,
              destinationFocus: _destinationFocus,
              swapTurns: _swapTurns,
              onAirport: _airport,
              onSwap: _swap,
            ),
            _DateCells(search: search, locked: locked, focusNode: _datesFocus),
            FieldError(search.errors['dates']),
          ],
          stubLead: TicketCell(
            label: 'Passengers',
            icon: TravelIcons.guests,
            value: FlightSearchController.passengersLabel(search.passengers),
            detail: search.cabin,
            spokenValue: search.partyLabel,
            onTap: locked ? null : () => showFlightPartySheet(context, search),
          ),
          action: Semantics(
            liveRegion: busy,
            child: DjlPill(
              // A filter re-search keeps the label, so the ticket in the
              // results' sheet keeps its height (PM decision 46).
              busy ? flightSearchingLabel : flightSearchLabel,
              // The full-width pill keeps the taller label's height, so a
              // label that wraps at large text never grows it mid-search;
              // the busy ring takes the glyph's slot.
              reserveLabels: const [flightSearchLabel, flightSearchingLabel],
              icon: TravelIcons.search,
              large: true,
              expand: true,
              busy: busy,
              onPressed: locked || search.retry.waiting ? null : _submit,
            ),
          ),
          // The reason Search is paused shows under it whenever a
          // Retry-After wait holds it, a failed filter re-search's too (PM
          // decisions 121 and 129 (5)): back on Explore the action is never
          // held without its countdown. Nothing joins it while the results
          // open over the ticket.
          footer: opening ? null : RetryWait(search.retry),
        ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(top: DjlSpace.sm),
            child: InlineNotice(
              message,
              tone: search.messageOffline ? DjlTone.warning : DjlTone.error,
              icon: search.messageOffline ? TravelIcons.offline : null,
            ),
          ),
      ],
    );
  }
}

/// The flight form's landmark, at its head or on Explore's cove.
const flightLandmark = 'Find a flight';

/// The flight ticket action's label at rest.
const flightSearchLabel = 'Search flights';

/// The flight ticket action's label while a new search from it runs (the
/// wording every ticket uses, PM decision 121).
const flightSearchingLabel = 'Searching flights';

/// The trip type: One way or Round trip on a sliding Lemon pill, each
/// announced with its selected state. When a label no longer fits half the
/// ticket (large text), the two become a single choice stacked as
/// full-width 14 radius rows (PM decision 109) instead of a control that
/// scrolls sideways and hides a label.
class _TripType extends StatelessWidget {
  const _TripType({required this.roundTrip, required this.onChanged});

  final bool roundTrip;
  final ValueChanged<bool>? onChanged;

  static const _labels = ['One way', 'Round trip'];

  /// Whether both labels fit their halves of a [width] wide switch (its
  /// 4 pt inset, each segment's 16 pt sides, its glyph below 175% text).
  static bool _fits(BuildContext context, double width) {
    final style = DjlType.of(context).geist(16, 700, height: 1.2);
    final glyph = djlTextScale(context) < 1.75
        ? TravelIcons.glyphSize(context, 20) + 8
        : 0.0;
    final half = (width - 8) / 2;
    return _labels.every((label) {
      final painter = TextPainter(
        text: TextSpan(text: trCopy(context, label), style: style),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final fits = painter.width + 32 + glyph <= half;
      painter.dispose();
      return fits;
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final onChanged = this.onChanged;
      // On the gutter, as the rows' words are ([TicketRows]).
      Widget inset(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: TicketCell.edge),
        child: child,
      );
      if (!_fits(context, constraints.maxWidth - 2 * TicketCell.edge)) {
        return inset(
          ChoiceGroup<bool>(
            label: 'Trip type',
            options: const [
              ChoiceOption(false, 'One way'),
              ChoiceOption(true, 'Round trip'),
            ],
            value: roundTrip,
            onChanged: onChanged,
            segmented: true,
          ),
        );
      }
      return inset(
        VerticalSwitch(
          frosted: false,
          choices: const [
            VerticalChoice('One way', TravelIcons.takeoff),
            VerticalChoice('Round trip', TravelIcons.swap),
          ],
          selected: roundTrip ? 1 : 0,
          onSelected: onChanged == null
              ? null
              : (index) => onChanged(index == 1),
        ),
      );
    },
  );
}

/// From and To on the route head, and the swap button on the seam under it
/// (on the short rule between them once the anchors stack).
class _RouteCells extends StatelessWidget {
  const _RouteCells({
    required this.search,
    required this.locked,
    required this.destinationFocus,
    required this.swapTurns,
    required this.onAirport,
    required this.onSwap,
  });

  final FlightSearchController search;
  final bool locked;
  final FocusNode destinationFocus;
  final double swapTurns;
  final ValueChanged<bool> onAirport;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final origin = search.origin;
    final destination = search.destination;
    final error = search.errors['destination'];
    Widget cell({required bool outbound, required bool end}) {
      final code = outbound ? origin : destination;
      final name = code.isEmpty ? null : search.airportName(code);
      return TicketCell(
        label: outbound ? 'From' : 'To',
        value: code.isEmpty ? null : code,
        placeholder: outbound ? 'Where from?' : 'Where to?',
        detail: name?.replaceFirst(RegExp(r' (International )?Airport$'), ''),
        // Read with its airport, as the ticket always read it ("From · YYZ,
        // Toronto Pearson"): the code alone does not say where it is.
        spokenValue: name == null ? null : '$code, $name',
        valueStyle: t.code,
        expand: false,
        end: end,
        // The Lemon dot marks the next empty end only: the arrival once the
        // departure is filled (mobile.md 6.4, PM decision 73).
        next: code.isEmpty && (outbound || origin.isNotEmpty),
        focusNode: outbound ? null : destinationFocus,
        error: outbound ? null : error,
        onTap: locked ? null : () => onAirport(outbound),
      );
    }

    // Read From, Swap, To, then a refused arrival's sentence (mobile.md
    // 6.8 reading order), also while the swap button sits on the seam under
    // the two ends.
    Widget ordered(double order, Widget child) => Semantics(
      container: true,
      sortKey: OrdinalSortKey(order),
      child: child,
    );
    final swap = ordered(
      1,
      _SwapButton(turns: swapTurns, onTap: locked ? null : onSwap),
    );
    final route = LayoutBuilder(
      builder: (context, constraints) {
        final stacked = RouteHead.stacks(context, constraints.maxWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RouteHead(
              from: ordered(0, cell(outbound: true, end: false)),
              to: (stacked) => ordered(2, cell(outbound: false, end: !stacked)),
              stackedTrailing: swap,
            ),
            // A refused arrival says why right under the route.
            ordered(3, FieldError(error)),
            // The seam between the route and the dates; the swap button sits
            // on it while the anchors are side by side.
            SizedBox(
              height: stacked ? DjlSpace.xl : DjlSpace.targetAndroid,
              child: Stack(
                alignment: Alignment.center,
                children: [const TicketSeam(), if (!stacked) swap],
              ),
            ),
          ],
        );
      },
    );
    return Semantics(container: true, explicitChildNodes: true, child: route);
  }
}

/// The 44 pt round swap button: half a turn in 200 ms on each swap, static
/// under reduced motion. It reads "Swap departure and arrival airports".
class _SwapButton extends StatelessWidget {
  const _SwapButton({required this.turns, required this.onTap});

  final double turns;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Pressable(
      onTap: onTap,
      selectionClick: true,
      semanticLabel: trCopy(context, 'Swap departure and arrival airports'),
      child: Container(
        width: DjlSpace.targetIos,
        height: DjlSpace.targetIos,
        decoration: BoxDecoration(
          color: DjlColor.paper,
          shape: BoxShape.circle,
          boxShadow: [
            ...DjlShadow.ring(.10),
            BoxShadow(
              color: DjlColor.ink.withValues(alpha: .08),
              offset: const Offset(0, 2),
              blurRadius: 6,
            ),
          ],
        ),
        alignment: Alignment.center,
        child: AnimatedRotation(
          turns: turns,
          duration: DjlMotion.of(context, DjlMotion.status),
          curve: DjlMotion.ease,
          child: TravelIcon(
            TravelIcons.swap,
            size: 20,
            color: enabled ? DjlColor.ink : DjlColor.control,
            strokeWidth: 1.8,
          ),
        ),
      ),
    );
  }
}

/// Depart and Return (or "Add return" on a one-way trip, which opens the
/// dates on Return and makes the trip a round trip once they are chosen).
/// From 130% text the two stack.
class _DateCells extends StatelessWidget {
  const _DateCells({
    required this.search,
    required this.locked,
    required this.focusNode,
  });

  final FlightSearchController search;
  final bool locked;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final error = search.errors['dates'];
    final stacked = djlStacks(context);
    void open({FlightDateEnd end = FlightDateEnd.depart, bool add = false}) =>
        showFlightDatesSheet(context, search, end: end, addReturn: add);
    final depart = TicketCell(
      label: 'Depart',
      value: shortDay(search.depart),
      detail: '${search.depart.year}',
      spokenValue: humanDay(search.depart),
      focusNode: focusNode,
      error: error,
      onTap: locked ? null : open,
    );
    final ret = search.roundTrip
        ? TicketCell(
            label: 'Return',
            value: shortDay(search.returnDate),
            detail: '${search.returnDate.year}',
            spokenValue: humanDay(search.returnDate),
            end: !stacked,
            error: error,
            onTap: locked ? null : () => open(end: FlightDateEnd.ret),
          )
        : TicketCell(
            label: 'Return',
            placeholder: 'Add return',
            end: !stacked,
            onTap: locked
                ? null
                : () => open(end: FlightDateEnd.ret, add: true),
          );
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          depart,
          const SizedBox(height: DjlSpace.xs),
          ret,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: depart),
        const SizedBox(width: DjlSpace.sm),
        Expanded(child: ret),
      ],
    );
  }
}

/// One fare in the results, as a fare stub card: each leg's times, airports,
/// duration and stops (one dot per stop airport on the route line, the stops
/// sentence under it), an amber "Next day" by a next-day arrival, a return
/// leg under a hairline, and the stub with the carrier, the fare and
/// baggage, and the trip total. No tier line (PM decision 26). The card reads
/// as one button whose label carries every visible field.
class FlightResult extends StatelessWidget {
  const FlightResult({
    required this.offer,
    required this.onTap,
    this.drawRoute = false,
    super.key,
  });
  final Offer offer;
  final VoidCallback onTap;

  /// Whether its route lines draw in the first time they paint under the
  /// results' [RouteDrawScope] (mobile.md 4.6).
  final bool drawRoute;

  @override
  Widget build(BuildContext context) {
    final line = fareLine(offer);
    return FareStubCard(
      legs: fareLegs(offer),
      fareLine: offer.title,
      baggage: line.isEmpty ? null : line,
      total: money(offer.totalMinor, offer.currency),
      semanticLabel: trCopy(context, fareCardLabel(offer)),
      onTap: onTap,
      routeDrawKey: drawRoute ? offer.id : null,
    );
  }
}
