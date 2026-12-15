import 'package:djl_contracts/djl_contracts.dart';

import '../../../../core/travel_format.dart' show zonePlace;

/// Traveler-facing names for the car enums. Unknown wire values (a later
/// contract version) show as sent instead of being guessed.
abstract final class CarLabels {
  static String vehicleClass(String wire) =>
      switch (VehicleClass.tryParse(wire)) {
        VehicleClass.economy => 'Economy',
        VehicleClass.compact => 'Compact',
        VehicleClass.midsize => 'Midsize',
        VehicleClass.fullsize => 'Full-size',
        VehicleClass.suv => 'SUV',
        VehicleClass.premium => 'Premium',
        VehicleClass.minivan => 'Minivan',
        null => wire,
      };

  static String transmission(String wire) =>
      switch (Transmission.tryParse(wire)) {
        Transmission.automatic => 'Automatic',
        Transmission.manual => 'Manual',
        null => wire,
      };

  /// A counter's zone as a place, "Toronto time", its last word bound to
  /// "time" with a no-break space so the label never splits before "time"
  /// (PM decision 132 (7)); a longer place ("Mexico City time") may still
  /// wrap between its own words. Read as the plain words.
  static String zoneLabel(String? zone) {
    final place = zonePlace(zone);
    final at = place.lastIndexOf(' ');
    return at < 0
        ? place
        : '${place.substring(0, at)}\u00A0${place.substring(at + 1)}';
  }

  static String driverAge(DriverAgeBand band) => switch (band) {
    DriverAgeBand.age21To24 => '21–24',
    DriverAgeBand.age25To69 => '25–69',
    DriverAgeBand.age70Plus => '70+',
  };

  /// The age band in words, for screen readers and the receipt.
  static String driverAgeWords(String wire) =>
      switch (DriverAgeBand.tryParse(wire)) {
        DriverAgeBand.age21To24 => 'Driver aged 21 to 24',
        DriverAgeBand.age25To69 => 'Driver aged 25 to 69',
        DriverAgeBand.age70Plus => 'Driver aged 70 or older',
        null => wire,
      };

  static String counter(String wire) => switch (RentalCounter.tryParse(wire)) {
    RentalCounter.inTerminal => 'Counter in the terminal',
    RentalCounter.shuttle => 'Free shuttle to the rental lot',
    null => wire,
  };

  static String fuel(String wire) => switch (wire) {
    'full_to_full' => 'Full to full',
    _ => wire,
  };

  static String mileage(CarDetails car) => switch (car.mileage) {
    'unlimited' => 'Unlimited mileage',
    'limited' => '${car.includedKm ?? 0} km included',
    _ => car.mileage,
  };

  static String days(int days) => days == 1 ? '1 day' : '$days days';

  static String seats(int seats) => seats == 1 ? '1 seat' : '$seats seats';

  static String bags(int bags) => bags == 1 ? '1 bag' : '$bags bags';

  static String doors(int doors) => doors == 1 ? '1 door' : '$doors doors';

  /// The country a counter is in, as the counter picker heads its group
  /// (sentence case, no flags). An unknown ISO code shows as sent.
  static String country(String iso) => switch (iso) {
    'CA' => 'Canada',
    'US' => 'United States',
    'BZ' => 'Belize',
    'GB' => 'United Kingdom',
    _ => iso,
  };

  /// "Kia Rio" and "or similar" from "Kia Rio or similar", so the card can
  /// set the example model's caveat lighter. A name without the caveat is
  /// returned whole with a null caveat: the app never adds one.
  static (String, String?) vehicleName(String name) {
    const caveat = ' or similar';
    if (name.length > caveat.length && name.endsWith(caveat)) {
      return (name.substring(0, name.length - caveat.length), 'or similar');
    }
    return (name, null);
  }
}
