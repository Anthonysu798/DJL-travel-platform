import 'package:djl_travel/core/travel_icons.dart';
import 'package:flutter_test/flutter_test.dart';

/// Finds rendered [TravelIcon]s showing [icon] (the Hugeicons counterpart of
/// `find.byIcon`).
Finder findTravelIcon(TravelIconData icon) => find.byWidgetPredicate(
  (widget) => widget is TravelIcon && identical(widget.icon, icon),
  description: 'TravelIcon',
);
