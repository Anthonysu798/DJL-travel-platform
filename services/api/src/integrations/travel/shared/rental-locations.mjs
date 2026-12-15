// Synthetic rental counters (docs/integrations/car-rentals-spec.md "Locations"). Every counter opens
// 07:00-23:00 local time; a pickup must start inside those hours. Deposits are held in the local currency.

export const counterHours = Object.freeze({ open: '07:00', close: '23:00' });

const location = (label, zone, country) => Object.freeze({ label, zone, country, counterHours });

export const rentalLocations = Object.freeze({
  YYZ: location('Toronto Pearson Airport', 'America/Toronto', 'CA'),
  YVR: location('Vancouver International Airport', 'America/Vancouver', 'CA'),
  YYC: location('Calgary International Airport', 'America/Edmonton', 'CA'),
  YUL: location('Montréal-Trudeau Airport', 'America/Toronto', 'CA'),
  BZE: location('Belize City Airport', 'America/Belize', 'BZ'),
  JFK: location('New York JFK Airport', 'America/New_York', 'US'),
  MIA: location('Miami International Airport', 'America/New_York', 'US'),
  LHR: location('London Heathrow Airport', 'Europe/London', 'GB'),
});

// Sales tax on the online rental charges, in basis points, and the counter (deposit) currency per country.
export const countryTerms = Object.freeze({
  CA: Object.freeze({ taxBps: 1300, currency: 'CAD' }),
  US: Object.freeze({ taxBps: 900, currency: 'USD' }),
  BZ: Object.freeze({ taxBps: 1250, currency: 'BZD' }),
  GB: Object.freeze({ taxBps: 2000, currency: 'GBP' }),
});

export const hasRentalLocation = code => typeof code === 'string' && Object.hasOwn(rentalLocations, code);
