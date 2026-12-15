import 'package:djl_travel/core/feedback.dart';
import 'package:djl_travel/core/i18n.dart';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/app_config.dart';
import '../../../../core/app_services.dart';
import '../../../../core/deadline_watch.dart';
import '../../../../core/travel_failure.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/widgets/travel_widgets.dart' show money;
import '../../../../ui/shell/shell.dart';
import '../../../../ui/ui.dart';
import '../../domain/rental_counters.dart';

/// Where the sandbox flow sends the traveler to try the Duffel test
/// location.
const _testCode = 'TEST';

/// The residences the sandbox ticket offers (ISO 3166 alpha-2; the API accepts any two capital letters).
const _residences = [
  ('CA', 'Canada'),
  ('US', 'United States'),
  ('GB', 'United Kingdom'),
  ('FR', 'France'),
  ('DE', 'Germany'),
  ('AU', 'Australia'),
  ('IE', 'Ireland'),
  ('MX', 'Mexico'),
];

String _residenceName(String code) {
  for (final (c, name) in _residences) {
    if (c == code) return name;
  }
  return code;
}

/// The sandbox rental search: the same ticket as Flights and Hotels. The
/// pick-up place, the pick-up and return days, the driver's age and residence
/// are cells that open a sheet; Search car rates ends the form.
class RentalSearch extends StatefulWidget {
  const RentalSearch({this.plan, super.key});
  final ({String code, DateTime start, DateTime end})? plan;
  @override
  State<RentalSearch> createState() => _RentalSearchState();
}

class _RentalSearchState extends State<RentalSearch> {
  late String location = widget.plan?.code ?? 'YYC';
  late DateTime start =
      widget.plan?.start ?? DateTime.now().add(const Duration(days: 35));
  late DateTime end =
      widget.plan?.end ?? DateTime.now().add(const Duration(days: 37));
  int age = 30;
  String country = 'CA';
  bool loading = false;
  String? error;

  @override
  void didUpdateWidget(RentalSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    final plan = widget.plan;
    if (plan == null || identical(oldWidget.plan, plan) || loading) return;
    location = plan.code;
    start = plan.start;
    end = plan.end;
    error = null;
  }

  int get days => _daysBetween(start, end);

  Future<void> chooseLocation() async {
    final picked = await showTaskSheet<String>(
      context,
      title: 'Pick-up and return',
      size: DjlSheetSize.medium,
      builder: (sheet) => ChoiceGroup<String>(
        label: 'Pick-up and return',
        options: [
          for (final c in rentalLocations)
            ChoiceOption(c.code, c.label, detail: c.code),
          if (testFixtures && providerSandbox)
            const ChoiceOption(
              _testCode,
              'Duffel Test Drive',
              detail: 'Test location',
            ),
        ],
        value: location,
        onChanged: (v) {
          TravelFeedback.selectionClick();
          Navigator.of(sheet).pop(v);
        },
      ),
    );
    if (mounted && picked != null) setState(() => location = picked);
  }

  Future<void> chooseDates() async {
    final range = await showTaskSheet<DateTimeRange>(
      context,
      title: 'Dates',
      builder: (sheet) => _RentalDates(start: start, end: end),
    );
    if (mounted && range != null) {
      setState(() {
        start = range.start;
        end = range.end;
      });
    }
  }

  Future<void> chooseAge() async {
    final draft = ValueNotifier<int>(age);
    final picked = await showTaskSheet<int>(
      context,
      title: 'Driver age',
      size: DjlSheetSize.medium,
      builder: (sheet) => ValueListenableBuilder<int>(
        valueListenable: draft,
        builder: (context, value, _) => DjlStepper(
          label: 'Driver age',
          value: value,
          min: 21,
          max: 99,
          describe: (v) => '$v',
          onChanged: (v) => draft.value = v,
        ),
      ),
      footer: (sheet) => ValueListenableBuilder<int>(
        valueListenable: draft,
        builder: (context, value, _) => DjlPill(
          'Done',
          semanticsLabel: trCopy(context, 'Done, driver age $value'),
          large: true,
          expand: true,
          onPressed: () => Navigator.of(sheet).pop(value),
        ),
      ),
    );
    if (mounted && picked != null) setState(() => age = picked);
  }

  Future<void> chooseResidence() async {
    final picked = await showTaskSheet<String>(
      context,
      title: 'Residence',
      size: DjlSheetSize.medium,
      builder: (sheet) => ChoiceGroup<String>(
        label: 'Residence',
        options: [
          for (final (code, name) in _residences)
            ChoiceOption(code, name, detail: code),
        ],
        value: country,
        onChanged: (v) {
          TravelFeedback.selectionClick();
          Navigator.of(sheet).pop(v);
        },
      ),
    );
    if (mounted && picked != null) setState(() => country = picked);
  }

  Future<void> search() async {
    if (loading) return;
    final service = AppScope.of(context);
    final criteria = {
      'pickup': location,
      'pickupDate': _day(start),
      'dropoffDate': _day(end),
      'age': '$age',
      'residence': country,
    };
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final rates = await service.session.api.client.carRates(criteria);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RentalPage(services: service, rates: rates),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => error = errorMessage(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget _datesRow(BuildContext context) {
    final stacked = djlStacks(context);
    TicketCell cell({required bool dropoff}) {
      final day = dropoff ? end : start;
      return TicketCell(
        label: dropoff ? 'Return' : 'Pick-up',
        value: shortDay(day),
        detail: '${day.year} · 10 am',
        spokenValue: '${humanDay(day)}, 10 am',
        end: dropoff && !stacked,
        onTap: loading ? null : chooseDates,
      );
    }

    final tag = days > 0 ? RouteTag(days == 1 ? '1 day' : '$days days') : null;
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cell(dropoff: false),
          if (tag != null)
            Padding(padding: const EdgeInsets.fromLTRB(6, 4, 6, 4), child: tag),
          cell(dropoff: true),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: cell(dropoff: false)),
        ?tag,
        Expanded(child: cell(dropoff: true)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final test = location == _testCode;
    final place = test ? null : rentalLocation(location);
    if (HomeSearchTheme.of(context) && !testFixtures) {
      Widget day(bool drop) {
        final date = drop ? end : start;
        final label = trCopy(context, drop ? 'Return' : 'Pick-up');
        return CompactField(
          trCopy(context, shortDay(date)),
          caption: '$label · 10:00',
          spoken: '$label, ${trCopy(context, humanDay(date))}, 10 am',
          icon: !drop || djlStacks(context) ? TravelIcons.calendar : null,
          inset: drop,
          onTap: loading ? null : chooseDates,
        );
      }

      return CompactSearch(
        location: CompactField(
          '$location · ${place?.label ?? ""}',
          caption: 'Pick-up and return',
          icon: TravelIcons.location,
          chevron: true,
          onTap: loading ? null : chooseLocation,
        ),
        dates: CompactSearch.pair(context, day(false), day(true)),
        party: CompactSearch.pair(
          context,
          CompactField(
            '$age',
            caption: 'Driver age',
            icon: TravelIcons.account,
            chevron: true,
            onTap: loading ? null : chooseAge,
          ),
          CompactField(
            trCopy(context, _residenceName(country)),
            caption: 'Residence',
            icon: djlStacks(context) ? TravelIcons.language : null,
            inset: true,
            chevron: true,
            onTap: loading ? null : chooseResidence,
          ),
        ),
        label: loading ? 'Searching…' : 'Search car rates',
        busy: loading,
        onSubmit: loading ? null : search,
        error: error,
      );
    }
    final stacked = djlStacks(context);
    final ageCell = TicketCell(
      label: 'Driver age',
      value: '$age',
      icon: TravelIcons.account,
      onTap: loading ? null : chooseAge,
    );
    final residenceCell = TicketCell(
      label: 'Residence',
      value: country,
      detail: _residenceName(country),
      icon: TravelIcons.location,
      onTap: loading ? null : chooseResidence,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchTicket(
          landmark: 'Rent a car',
          locked: loading,
          error: error,
          face: [
            TicketCell(
              label: 'Pick-up and return',
              value: test ? 'Duffel Test Drive' : (place?.code ?? location),
              detail: test ? 'Test location' : place?.label,
              spokenValue: test
                  ? 'Duffel Test Drive, test location'
                  : '${place?.code ?? location}, ${place?.label ?? ''}',
              icon: TravelIcons.location,
              valueStyle: t.geist(22, 740, height: 1.15, trackingEm: -.02),
              onTap: loading ? null : chooseLocation,
            ),
            const TicketSeam(),
            _datesRow(context),
          ],
          stubLead: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [ageCell, residenceCell],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: ageCell),
                    Expanded(child: residenceCell),
                  ],
                ),
          action: DjlPill(
            loading ? 'Searching…' : 'Search car rates',
            reserveLabels: const ['Search car rates', 'Searching…'],
            icon: TravelIcons.search,
            large: true,
            expand: true,
            busy: loading,
            onPressed: loading ? null : search,
          ),
        ),
        SizeMotion(
          alignment: Alignment.topCenter,
          child: providerSandbox && testFixtures && !test
              ? Padding(
                  padding: const EdgeInsets.only(top: DjlSpace.sm),
                  child: DjlPill(
                    'Try Duffel Test Drive',
                    tone: PillTone.outline,
                    expand: true,
                    onPressed: loading
                        ? null
                        : () {
                            TravelFeedback.selectionClick();
                            setState(() => location = _testCode);
                            search();
                          },
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: DjlSpace.sm),
        Text(
          trCopy(
            context,
            'Test inventory only. Reserve eligible cars and pay at the counter.',
          ),
          textAlign: TextAlign.center,
          style: t.geist(13, 480, height: 1.4, color: t.secondary),
        ),
      ],
    );
  }
}

String _day(DateTime d) => d.toIso8601String().substring(0, 10);

int _daysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// The pick-up and return days: the range calendar, the summary and Done.
class _RentalDates extends StatefulWidget {
  const _RentalDates({required this.start, required this.end});
  final DateTime start;
  final DateTime end;
  @override
  State<_RentalDates> createState() => _RentalDatesState();
}

class _RentalDatesState extends State<_RentalDates> {
  late DateTime _start;
  DateTime? _end;
  bool _settingEnd = true;
  late final DateTime _today = _plain(DateTime.now());
  late final DateTime _last = _today.add(const Duration(days: 540));
  ScrollController? _scroll;

  static DateTime _plain(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void initState() {
    super.initState();
    _start = _plain(widget.start);
    _end = _plain(widget.end);
  }

  List<DateTime> get _months {
    final out = <DateTime>[];
    for (
      var m = DateTime(_today.year, _today.month);
      !m.isAfter(_last);
      m = DateTime(m.year, m.month + 1)
    ) {
      out.add(m);
    }
    return out;
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  void _tap(DateTime day) {
    TravelFeedback.selectionClick();
    setState(() {
      final end = _end;
      if (!_settingEnd) {
        _start = day;
        if (end != null && !end.isAfter(day)) _end = null;
        _settingEnd = true;
      } else if (day.isAfter(_start)) {
        _end = day;
        _settingEnd = false;
      } else {
        _start = day;
        _end = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final end = _end;
    final n = end == null ? null : _daysBetween(_start, end);
    final months = _months;
    final summary = end == null
        ? 'Pick-up ${shortDay(_start)} · choose the return day'
        : '${dayRange(_start, end)} · ${n == 1 ? '1 day' : '$n days'}';
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = RangeCalendar.sidePadding(
          context,
          constraints.maxWidth,
          DjlSpace.gutter,
        );
        if (_scroll == null) {
          // Open on the pick-up month: each month before it is a heading,
          // the weekday line and its week rows.
          final width = constraints.maxWidth - 2 * side;
          final cell = RangeCalendar.dayHeight(context, width);
          var offset = 0.0;
          for (final m in months) {
            if (m.year == _start.year && m.month == _start.month) break;
            final lead = m.weekday % 7;
            final rows =
                ((lead + DateUtils.getDaysInMonth(m.year, m.month)) / 7).ceil();
            offset += 60 + rows * cell + DjlSpace.lg;
          }
          _scroll = ScrollController(initialScrollOffset: offset);
        }
        return SheetScrollBody(
          controller: _scroll,
          pinFooter: true,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, DjlSpace.xs, side, 0),
              sliver: SliverList.builder(
                itemCount: months.length,
                itemBuilder: (context, i) => RangeCalendar(
                  months: [months[i]],
                  today: _today,
                  firstDay: _today,
                  lastDay: _last,
                  start: _start,
                  end: end,
                  startRole: 'pick-up',
                  endRole: 'return',
                  rangeRole: 'in your rental',
                  onDay: _tap,
                ),
              ),
            ),
          ],
          summary: Semantics(
            container: true,
            liveRegion: true,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: side),
              child: AnimatedSwitcher(
                duration: DjlMotion.of(context, DjlMotion.fast),
                child: Text(
                  trCopy(context, summary),
                  key: ValueKey(summary),
                  style: t.geist(15, 600, height: 1.35),
                ),
              ),
            ),
          ),
          footer: Padding(
            padding: const EdgeInsets.only(top: DjlSpace.sm),
            child: DjlPill(
              n == null ? 'Done' : 'Done · ${n == 1 ? '1 day' : '$n days'}',
              large: true,
              expand: true,
              onPressed: end == null
                  ? null
                  : () => Navigator.of(
                      context,
                    ).pop(DateTimeRange(start: _start, end: end)),
            ),
          ),
        );
      },
    );
  }
}

/// A paper card with the app's resting shadow ring.
class _Paper extends StatelessWidget {
  const _Paper({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: DjlColor.paper,
      borderRadius: BorderRadius.circular(DjlRadius.card),
      boxShadow: DjlShadow.rest,
    ),
    child: Padding(padding: const EdgeInsets.all(DjlSpace.md), child: child),
  );
}

/// A short staggered entrance for a list row; static under Reduce Motion.
class _Enter extends StatelessWidget {
  const _Enter({required this.index, required this.child});
  final int index;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final extra = Duration(
      milliseconds: DjlMotion.stagger.inMilliseconds * (index > 5 ? 5 : index),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: DjlMotion.of(context, DjlMotion.enter + extra),
      curve: Interval(
        DjlMotion.enter.inMilliseconds == 0
            ? 0
            : extra.inMilliseconds / (DjlMotion.enter + extra).inMilliseconds,
        1,
        curve: DjlMotion.ease,
      ),
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - v)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

class RentalPage extends StatefulWidget {
  const RentalPage({
    required this.services,
    this.rates,
    this.initial,
    super.key,
  });
  final AppServices services;
  final RentalRates? rates;
  final RentalReservation? initial;
  @override
  State<RentalPage> createState() => _RentalPageState();
}

class _RentalPageState extends State<RentalPage> {
  late final _session = widget.services.session;
  late final int _generation;
  DjlClient get api => _session.api.client;
  bool get _active =>
      mounted &&
      identical(widget.services.session, _session) &&
      _generation == _session.generation;
  bool get _canReserve =>
      providerSandbox && _session.api.requiredProfile != TravelProfile.mock;

  bool _reservable(RentalRate rate) =>
      _canReserve &&
      rate.paymentType == 'postpaid' &&
      rate.totalMinor > 0 &&
      (rate.rateKey?.trim().isNotEmpty ?? false);

  void _changed() {
    if (!mounted || _active) return;
    for (final field in [given, family, dob, email, phone]) {
      field.clear();
    }
    setState(() {
      current = null;
      saved = null;
      busy = accepted = false;
      error = null;
    });
  }

  RentalReservation? current;
  List<RentalReservation>? saved;
  String? error;
  bool busy = false, accepted = false;
  final given = TextEditingController(),
      family = TextEditingController(),
      dob = TextEditingController(),
      email = TextEditingController(),
      phone = TextEditingController();
  @override
  void initState() {
    super.initState();
    _generation = _session.generation;
    _session.addListener(_changed);
    current = widget.initial;
    if (widget.rates == null && current == null && _session.alias != null) {
      load();
    }
  }

  @override
  void dispose() {
    _session.removeListener(_changed);
    for (final c in [given, family, dob, email, phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    if (!_active || _session.alias == null) return;
    try {
      final rows = await api.rentals();
      if (_active) {
        setState(() {
          saved = rows.items;
          error = null;
        });
      }
    } catch (e) {
      if (_active) setState(() => error = errorMessage(e));
    }
  }

  Future<void> run(Future<RentalReservation> Function() call) async {
    if (!_active || _session.alias == null || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await call();
      if (!mounted || !_active) return;
      if (current == null) {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) =>
                RentalPage(services: widget.services, initial: result),
          ),
        );
        if (widget.rates == null) await load();
      } else {
        setState(() => current = result);
      }
    } catch (e) {
      if (_active) setState(() => error = errorMessage(e));
    } finally {
      if (_active) setState(() => busy = false);
    }
  }

  Future<void> cancel(RentalReservation r) async {
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel this rental for free?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep rental'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel reservation'),
          ),
        ],
      ),
    );
    if (_active && ok == true) {
      await run(() => api.cancelRental(r.id, const Empty()));
    }
  }

  Widget field(
    String label,
    TextEditingController controller, [
    TextInputType? type,
  ]) => Padding(
    padding: const EdgeInsets.only(top: DjlSpace.sm),
    child: BrandField(controller: controller, label: label, keyboardType: type),
  );

  /// A quiet line of the reservation, as the receipt states it.
  Widget fact(String value, {bool selectable = false}) {
    final t = DjlType.of(context);
    final style = t.geist(15, 620, height: 1.3);
    return Padding(
      padding: const EdgeInsets.only(top: DjlSpace.xs),
      child: selectable
          ? SelectableText(value, style: style)
          : Text(trCopy(context, value), style: style),
    );
  }

  List<Widget> detail(RentalReservation r, BuildContext boundary) {
    final t = DjlType.of(context);
    final expired =
        r.status == 'quoted' &&
        untilInstant(
              r.expiresAt,
              effectiveNow(boundary, widget.services.clock()),
            ) ==
            null;
    final days = _daysBetween(
      DateTime.tryParse(r.pickupDate) ?? DateTime.now(),
      DateTime.tryParse(r.dropoffDate) ?? DateTime.now(),
    );
    return [
      _Paper(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.vehicle, style: t.geist(22, 740, height: 1.2)),
            const SizedBox(height: DjlSpace.xxs),
            Text(
              '${r.supplier} · ${r.status}',
              style: t.geist(14, 520, height: 1.3, color: t.secondary),
            ),
            if (r.confirmation != null)
              fact('Confirmation · ${r.confirmation}', selectable: true),
            if (r.driverName != null) fact('Driver · ${r.driverName}'),
            if (r.confirmedAt != null) fact('Confirmed · ${r.confirmedAt}'),
            const SizedBox(height: DjlSpace.md),
            const Hairline(),
            const SizedBox(height: DjlSpace.xs),
            Text(r.location, style: t.geist(16, 640, height: 1.3)),
            const SizedBox(height: DjlSpace.xxs),
            Text(
              '${r.pickupDate} to ${r.dropoffDate} · 10 am',
              style: t.geist(14, 500, height: 1.35, color: t.secondary),
            ),
            if (days > 0)
              Padding(
                padding: const EdgeInsets.only(top: DjlSpace.xs),
                child: RouteTag(days == 1 ? '1 day' : '$days days'),
              ),
            const SizedBox(height: DjlSpace.xs),
            Text(
              'Age at pick-up · ${r.age}  /  Residence · ${r.residence}',
              style: t.geist(14, 500, height: 1.35, color: t.secondary),
            ),
            for (final line in r.terms)
              Padding(
                padding: const EdgeInsets.only(top: DjlSpace.xs),
                child: Text(
                  line,
                  style: t.geist(14, 480, height: 1.4, color: t.secondary),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: DjlSpace.sm),
      _Paper(
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: DjlSpace.sm,
          runSpacing: DjlSpace.xs,
          children: [
            Text(
              money(r.totalMinor, r.currency),
              style: t.geist(24, 760, height: 1.15, trackingEm: -.02),
            ),
            Text(
              trCopy(context, 'Pay at the counter'),
              style: t.geist(14, 540, height: 1.3, color: t.secondary),
            ),
          ],
        ),
      ),
      if (expired && !busy) ...[
        Semantics(
          liveRegion: true,
          child: fact(TravelFailure.messageForCode('quote_expired')),
        ),
        DjlPill(
          'Change search',
          expand: true,
          onPressed: () => Navigator.maybePop(context),
        ),
      ] else if (r.status == 'quoted' && _canReserve) ...[
        const SizedBox(height: DjlSpace.lg),
        Text(
          trCopy(context, 'Use synthetic details for this test booking.'),
          style: t.geist(14, 500, height: 1.4, color: t.secondary),
        ),
        field('Given name', given),
        field('Family name', family),
        field('Birth date (YYYY-MM-DD)', dob, TextInputType.datetime),
        field('Email', email, TextInputType.emailAddress),
        field('Phone with country code', phone, TextInputType.phone),
        const SizedBox(height: DjlSpace.sm),
        ConsentRow(
          text: 'I accept the terms and the total due at the counter.',
          value: accepted,
          onChanged: (v) {
            TravelFeedback.selectionClick();
            setState(() => accepted = v);
          },
        ),
        const SizedBox(height: DjlSpace.sm),
        DjlPill(
          'Reserve car',
          large: true,
          expand: true,
          busy: busy,
          onPressed: busy || !accepted
              ? null
              : () => run(
                  () => api.reserveRental(
                    ReserveRental(
                      quoteId: r.id,
                      acceptedTotalMinor: r.totalMinor,
                      currency: r.currency,
                      driver: RentalDriver(
                        givenName: given.text.trim(),
                        familyName: family.text.trim(),
                        bornOn: dob.text.trim(),
                        email: email.text.trim(),
                        phone: phone.text.replaceAll(RegExp(r'[ ().-]'), ''),
                      ),
                    ),
                  ),
                ),
        ),
      ],
      if (_canReserve && r.status == 'confirmed' && r.freeCancellation) ...[
        const SizedBox(height: DjlSpace.md),
        DjlPill(
          'Cancel reservation',
          tone: PillTone.outline,
          large: true,
          expand: true,
          onPressed: busy ? null : () => cancel(r),
        ),
      ],
      if (['pending', 'cancelling'].contains(r.status))
        Padding(
          padding: const EdgeInsets.only(top: DjlSpace.md),
          child: Text(
            'Waiting for Duffel. Check car reservations in My trips.',
            style: t.geist(14, 500, height: 1.4, color: t.secondary),
          ),
        ),
    ];
  }

  Widget rate(RentalRate r, int index, bool signed) {
    final t = DjlType.of(context);
    final quiet = t.geist(14, 500, height: 1.35, color: t.secondary);
    final postpaid = _reservable(r);
    final stack = djlStacks(context) || MediaQuery.sizeOf(context).width < 460;
    final action = postpaid && signed
        ? DjlPill(
            'Check final price',
            expand: stack,
            onPressed: busy
                ? null
                : () => run(
                    () => api.rentalQuote(
                      RentalQuoteRequest(rateKey: r.rateKey!),
                    ),
                  ),
          )
        : null;
    final price = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          money(r.totalMinor, r.currency),
          style: t.geist(22, 760, height: 1.15, trackingEm: -.02),
        ),
        Text(
          trCopy(context, postpaid ? 'Pay at the counter' : 'Comparison only'),
          style: quiet,
        ),
      ],
    );
    return _Enter(
      index: index,
      child: Padding(
        padding: const EdgeInsets.only(bottom: DjlSpace.sm),
        child: _Paper(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                trCopy(context, r.vehicle),
                style: t.geist(18, 700, height: 1.25),
              ),
              const SizedBox(height: DjlSpace.xxs),
              Text(
                trCopy(context, '${r.supplier} · ${r.category}'),
                style: quiet,
              ),
              const SizedBox(height: DjlSpace.xs),
              Wrap(
                spacing: DjlSpace.md,
                runSpacing: DjlSpace.xxs,
                children: [
                  _Spec(TravelIcons.seats, '${r.seats} seats'),
                  _Spec(TravelIcons.transmission, r.transmission),
                ],
              ),
              const SizedBox(height: DjlSpace.sm),
              const Hairline(),
              const SizedBox(height: DjlSpace.sm),
              if (action == null)
                price
              else if (stack) ...[
                price,
                const SizedBox(height: DjlSpace.sm),
                action,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: price),
                    const SizedBox(width: DjlSpace.sm),
                    action,
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget saveRow(RentalReservation r, int index) {
    final t = DjlType.of(context);
    return _Enter(
      index: index,
      child: Padding(
        padding: const EdgeInsets.only(bottom: DjlSpace.sm),
        child: Pressable.card(
          onTap: busy ? null : () => run(() async => r),
          child: _Paper(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trCopy(context, r.vehicle),
                        style: t.geist(16, 680, height: 1.3),
                      ),
                      const SizedBox(height: DjlSpace.xxs),
                      Text(
                        trCopy(context, '${r.pickupDate} · ${r.status}'),
                        style: t.geist(
                          14,
                          500,
                          height: 1.35,
                          color: t.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const TravelIcon(
                  TravelIcons.next,
                  size: 18,
                  color: DjlColor.ink,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final rates = widget.rates;
    final signed = widget.services.session.alias != null;
    if (!_active || (rates == null && !signed)) {
      return Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(DjlSpace.gutter),
              child: Text(
                trCopy(
                  context,
                  signed ? 'Check My Trips' : 'Sign in to see your trips',
                ),
              ),
            ),
          ),
        ),
      );
    }
    final note = t.geist(14, 500, height: 1.4, color: t.secondary);
    return Scaffold(
      backgroundColor: DjlColor.paper,
      appBar: AppBar(
        backgroundColor: DjlColor.paper,
        surfaceTintColor: Colors.transparent,
        title: Text(
          trCopy(
            context,
            current != null
                ? 'Car reservation'
                : rates != null
                ? 'Car rates'
                : 'My car reservations',
          ),
        ),
        actions: [
          if (current == null && rates == null)
            IconButton(
              onPressed: load,
              icon: const TravelIcon(TravelIcons.refresh),
              tooltip: trCopy(context, 'Refresh'),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            DjlSpace.document,
            DjlSpace.sm,
            DjlSpace.document,
            DjlSpace.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (current case final rental?)
                DeadlineWatch(
                  clock: widget.services.clock,
                  instants: [if (rental.status == 'quoted') rental.expiresAt],
                  builder: (context) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: detail(rental, context),
                  ),
                )
              else if (rates != null) ...[
                if (rates.testLocation)
                  Padding(
                    padding: const EdgeInsets.only(bottom: DjlSpace.xs),
                    child: Text(
                      trCopy(context, 'Duffel Test Drive · fictional location'),
                      style: note,
                    ),
                  ),
                if (!signed && rates.items.any(_reservable))
                  Padding(
                    padding: const EdgeInsets.only(bottom: DjlSpace.xs),
                    child: Text(
                      trCopy(
                        context,
                        'Sign in under Profile before reserving.',
                      ),
                      style: note,
                    ),
                  ),
                if (rates.items.isEmpty) ...[
                  const SizedBox(height: 32),
                  const Center(
                    child: TravelIcon(
                      TravelIcons.car,
                      size: 44,
                      color: DjlColor.ink,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    trCopy(context, 'No cars available'),
                    style: t.title2,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    trCopy(
                      context,
                      testFixtures
                          ? 'No cars returned. Try Duffel Test Drive in Cars.'
                          : 'Try a different location or dates.',
                    ),
                    style: note,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  DjlPill(
                    'Change search',
                    expand: true,
                    large: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
                for (final (i, r) in rates.items.indexed) rate(r, i, signed),
              ] else ...[
                if (saved == null && error == null)
                  const LinearProgressIndicator(),
                if (saved?.isEmpty ?? false)
                  Text(
                    trCopy(context, 'No car reservations yet.'),
                    style: note,
                  ),
                for (final (i, r) in (saved ?? <RentalReservation>[]).indexed)
                  saveRow(r, i),
              ],
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: DjlSpace.sm),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      trCopy(context, error!),
                      style: t.geist(
                        14,
                        540,
                        height: 1.4,
                        color: DjlColor.error,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A spec in a rate card: a small glyph and its words.
class _Spec extends StatelessWidget {
  const _Spec(this.icon, this.text);
  final TravelIconData icon;
  final String text;
  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TravelIcon(icon, size: 16, color: t.secondary),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            trCopy(context, text),
            style: t.geist(14, 520, height: 1.3),
          ),
        ),
      ],
    );
  }
}
