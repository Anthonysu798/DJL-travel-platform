import 'package:flutter/material.dart';

import '../../../../core/app_router.dart';
import '../pages/booking_searches.dart';
import '../../../../core/i18n.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/widgets/retry_wait.dart';
import '../../../../ui/ui.dart';
import '../../../hotels/presentation/pages/hotel_pickers.dart';
import '../../../hotels/presentation/pages/hotels_page.dart';

/// The home ticket and its pushed results share the same search and pickers.
class HomeStayForm extends StatelessWidget {
  const HomeStayForm({required this.searches, super.key});

  final ExploreSearches searches;
  HotelSearchController get _search => searches.hotels;

  Future<void> _submit(BuildContext context) async {
    if (_search.searching || _search.opening || _search.retry.waiting) return;
    final sending = _search.search();
    if (_search.searching) {
      await searches.openResults(
        context,
        HotelResultsRoute(_search),
        _search.holdWhileOpening,
      );
    }
    await sending;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_search, _search.errors, _search.retry]),
    builder: (context, _) {
      final locked = _search.searching || _search.opening;
      final guests = _search.guests;
      final adults = trCopy(context, guests == 1 ? 'adult' : 'adults');
      final place = _search.destination.text.trim();
      Widget date(bool out) {
        final day = out ? _search.checkOut : _search.checkIn;
        final label = out ? 'Check-out' : 'Check-in';
        return CompactField(
          trCopy(context, shortDay(day)),
          caption: label,
          icon: !out || djlStacks(context) ? TravelIcons.calendar : null,
          inset: out,
          spoken:
              '${trCopy(context, label)}, ${trCopy(context, humanDay(day))}',
          onTap: locked
              ? null
              : () => showStayDatesPicker(context, _search, checkOut: out),
        );
      }

      return CompactSearch(
        location: CompactField(
          place.isEmpty
              ? trCopy(context, 'City, area or property name')
              : place,
          caption: 'Destination',
          icon: TravelIcons.location,
          chevron: true,
          onTap: locked ? null : () => showDestinationPicker(context, _search),
        ),
        dates: CompactSearch.pair(context, date(false), date(true)),
        party: CompactField(
          '$guests $adults • ${trCopy(context, '1 room')}',
          icon: TravelIcons.account,
          chevron: true,
          onTap: locked ? null : () => showGuestsPicker(context, _search),
        ),
        error: _search.errors['destination'] ?? _search.errors['dates'],
        label: locked ? hotelSearchingLabel : hotelSearchLabel,
        busy: locked,
        onSubmit: locked || _search.retry.waiting
            ? null
            : () => _submit(context),
        footer: RetryWait(_search.retry),
      );
    },
  );
}
