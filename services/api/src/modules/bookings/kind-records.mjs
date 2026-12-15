// Per-kind detail rows written in the purchase transaction, beside travel_bookings. A kind without an
// entry stores only the booking row. The migration's deferred constraint trigger rejects a car booking
// that commits without its travel_car_rentals row.

/** Column values for travel_car_rentals from a car offer's server-built details. */
export function carRentalRow(bookingId, details, now) {
  return {
    booking_id: bookingId,
    pickup_location: details.pickup,
    dropoff_location: details.dropoff,
    pickup_local: details.pickupLocal,
    pickup_time_zone: details.pickupZone,
    dropoff_local: details.dropoffLocal,
    dropoff_time_zone: details.dropoffZone,
    rental_days: details.rentalDays,
    vehicle_class: details.vehicleClass,
    transmission: details.transmission,
    supplier: details.supplier,
    mileage_policy: details.mileage,
    included_km: details.includedKm,
    extra_km_minor: details.extraKmMinor,
    driver_age_band: details.driverAgeBand,
    base_minor: details.baseMinor,
    young_driver_fee_minor: details.youngDriverFeeMinor,
    one_way_fee_minor: details.oneWayFeeMinor,
    tax_minor: details.taxMinor,
    deposit_minor: details.depositMinor,
    deposit_currency: details.depositCurrency,
    created_at: now,
  };
}

const writers = Object.freeze({
  car: async (connection, booking, now) => {
    const row = carRentalRow(booking.id, booking.offer.details, now);
    const columns = Object.keys(row);
    await connection.query(
      `INSERT INTO travel_car_rentals(${columns.join(',')}) VALUES(${columns.map((_, index) => '$' + (index + 1)).join(',')})`,
      Object.values(row));
  },
});

/** Writes the kind's detail row for a just-inserted booking, if the kind keeps one. */
export async function writeKindRecord(connection, booking, now) {
  if (Object.hasOwn(writers, booking.kind)) await writers[booking.kind](connection, booking, now);
}
