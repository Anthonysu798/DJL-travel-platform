/// Request field names the API puts in Error.error.field, grouped by the
/// input each one belongs to. A form maps them to its own inputs; the names
/// are never shown to the traveler.
abstract final class ServerFields {
  /// The pickup date input. Car quotes may name startDate instead of
  /// pickupDate; the pickup time sits beside the date.
  static const pickupDate = {'pickupDate', 'startDate', 'pickupTime'};

  /// The drop-off date input (dropoffDate, or endDate on a quote).
  static const dropoffDate = {'dropoffDate', 'endDate', 'dropoffTime'};

  /// The lead traveler or driver name (checkout) and the saved name.
  static const travelerName = {'passengerName', 'name'};

  /// The contact email (checkout) and the saved email.
  static const contactEmail = {'contactEmail', 'email'};

  /// Expands {group of server names: input} into {server name: input}.
  static Map<String, T> map<T>(Map<Set<String>, T> groups) => {
    for (final MapEntry(key: names, value: input) in groups.entries)
      for (final name in names) name: input,
  };
}
