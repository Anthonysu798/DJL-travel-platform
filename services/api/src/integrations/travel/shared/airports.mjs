import { dayMs, localInstant, wallTime } from './time.mjs';

export const airports = {
  YYZ: { label: 'Toronto', zone: 'America/Toronto', at: [43.6777, -79.6248] },
  BZE: { label: 'Belize City', zone: 'America/Belize', at: [17.5391, -88.3082] },
  LGA: { label: 'New York', zone: 'America/New_York', at: [40.7769, -73.874] },
  JFK: { label: 'New York', zone: 'America/New_York', at: [40.6413, -73.7781] },
  MIA: { label: 'Miami', zone: 'America/New_York', at: [25.7959, -80.287] },
  YUL: { label: 'Montréal', zone: 'America/Toronto', at: [45.4706, -73.7408] },
  YVR: { label: 'Vancouver', zone: 'America/Vancouver', at: [49.1951, -123.1779] },
  YYC: { label: 'Calgary', zone: 'America/Edmonton', at: [51.1215, -114.0076] },
  LHR: { label: 'London', zone: 'Europe/London', at: [51.47, -0.4543] },
  CDG: { label: 'Paris', zone: 'Europe/Paris', at: [49.0097, 2.5479] },
  HND: { label: 'Tokyo', zone: 'Asia/Tokyo', at: [35.5494, 139.7798] },
};

export const hasAirport = code => typeof code === 'string' && Object.hasOwn(airports, code);

// Block time from great-circle distance at a typical 810 km/h plus taxi time, rounded to 5 minutes.
export function blockMinutes(origin, destination) {
  const rad = degrees => degrees * Math.PI / 180;
  const [lat1, lon1] = airports[origin].at, [lat2, lon2] = airports[destination].at;
  const h = Math.sin(rad(lat2 - lat1) / 2) ** 2 + Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(rad(lon2 - lon1) / 2) ** 2;
  const km = 2 * 6371 * Math.asin(Math.sqrt(h));
  return Math.round((30 + km / 13.5) / 5) * 5;
}

export function scheduledLeg(origin, destination, departureLocal) {
  const minutes = blockMinutes(origin, destination);
  const arrivalLocal = wallTime(new Date(+localInstant(departureLocal, airports[origin].zone) + minutes * 60_000), airports[destination].zone);
  return {
    origin, destination, originLabel: airports[origin].label, destinationLabel: airports[destination].label,
    departureLocal, arrivalLocal, departureTimeZone: airports[origin].zone, arrivalTimeZone: airports[destination].zone,
    dayOffset: Math.round((Date.parse(arrivalLocal.slice(0, 10)) - Date.parse(departureLocal.slice(0, 10))) / dayMs),
    durationMinutes: minutes, stops: 0,
  };
}
