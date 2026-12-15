// Parity matrix for the travel catalog: each case is [label, fn(api)], api = { searchOffers, getOffer, reprice, cancellationTerms, catalogPage }.
// offer-parity.json holds a SHA-256 of each case result captured from the pre-registry adapter (see that file).
const hotelIds = ['hotel-refund','hotel-nonrefundable','hotel-reprice','hotel-sold-out','hotel-timeout','hotel-unavailable','hotel-long-name','hotel-refund-outage','hotel-toronto-harbourfront','hotel-toronto-yorkville','hotel-vancouver-coal-harbour','hotel-banff-pines','hotel-whistler-creekside','hotel-tofino-shore','hotel-muskoka-cottages','hotel-quebec-rempart','hotel-new-york-midtown','hotel-london-southbank','hotel-tokyo-garden','hotel-paris-rive-gauche'];
const flightIds = ['flight-overnight','flight-direct','flight-risk-decline','flight-premium','flight-return-unavailable','flight-business','flight-risk'];
const hotelInputs = [{}, { startDate: '2027-03-10', endDate: '2027-03-14', quantity: 3 }, { checkIn: '2027-11-06', checkOut: '2027-11-07', guests: '2' }, { startDate: '2027-03-28', endDate: '2027-04-02' }];
const flightInputs = [{}, { origin: 'YYZ', destination: 'BZE', startDate: '2027-03-13', endDate: '2027-03-17', guests: '2' },
  { origin: 'yvr', destination: 'hnd', departureDate: '2027-05-01', returnDate: '2027-05-20', passengers: 3 },
  { origin: 'YYZ', destination: 'LHR', startDate: '2027-03-27' }, { origin: 'BZE', destination: 'MIA', startDate: '2027-11-07', endDate: '2027-11-08' },
  { origin: 'JFK', destination: 'BZE', startDate: '2027-02-07', cabin: 'business' }];
export const cases = [];
const add = (label, fn) => cases.push([label, fn]);
for (const input of [{}, { destination: 'Toronto' }, { q: 'london' }, { category: 'SKI' }, { destination: 'Belize City', checkIn: '2027-02-06', checkOut: '2027-02-09', guests: 2 }, { destination: 'nowhere' }])
  add('search hotel ' + JSON.stringify(input), api => api.searchOffers('hotel', input));
for (const input of [...flightInputs, { origin: 'XXX', destination: 'BZE' }, { origin: 'YYZ', destination: 'YYZ' }])
  add('search flight ' + JSON.stringify(input), api => api.searchOffers('flight', input));
for (const id of hotelIds) for (const input of hotelInputs) add('get ' + id + ' ' + JSON.stringify(input), api => api.getOffer(id, input));
for (const id of flightIds) for (const input of flightInputs) add('get ' + id + ' ' + JSON.stringify(input), api => api.getOffer(id, input));
add('get flight-business cabin economy', api => api.getOffer('flight-business', { cabin: 'economy' }));
add('get flight-direct cabin economy', api => api.getOffer('flight-direct', { cabin: 'Economy' }));
add('get unknown', api => api.getOffer('nope', {}));
add('hotel bad nights', api => api.getOffer('hotel-refund', { startDate: '2027-03-01', endDate: '2027-04-15' }));
add('hotel bad date', api => api.getOffer('hotel-refund', { startDate: '2027-02-30' }));
add('hotel bad quantity', api => api.getOffer('hotel-refund', { quantity: 10 }));
add('flight return before', api => api.getOffer('flight-direct', { startDate: '2027-03-10', endDate: '2027-03-09' }));
add('flight bad route', api => api.getOffer('flight-direct', { origin: 'ZZZ' }));
for (const id of [...hotelIds, ...flightIds]) for (const scenario of [undefined, 'sold_out', 'rate_changes_then_expires', 'unavailable_return'])
  add('reprice ' + id + ' ' + scenario, api => api.reprice(api.getOffer(id, id.startsWith('flight') ? flightInputs[1] : hotelInputs[1]), scenario));
for (const id of [...hotelIds, ...flightIds]) add('terms ' + id, api => {
  const t = api.cancellationTerms(api.getOffer(id, id.startsWith('flight') ? flightInputs[2] : hotelInputs[2]));
  return { feeMinor: t.feeMinor, deadline: t.deadline.toISOString() };
});
for (const [kind, query] of [['hotel', {}], ['hotel', { sort: 'price' }], ['hotel', { sort: 'rating', limit: '5' }], ['hotel', { refundable: 'true', sort: 'price', limit: '3' }],
  ['hotel', { limit: '3', cursor: 'hotel-reprice' }], ['flight', { sort: 'duration' }], ['flight', { cabin: 'economy' }], ['flight', { stops: '0', sort: 'price' }],
  ['flight', { origin: 'YVR', destination: 'HND', startDate: '2027-04-04', sort: 'price', cabin: 'business' }], ['hotel', { limit: '0' }], ['hotel', { cursor: 'missing' }],
  ['flight', { cabin: 'any', stops: '1', limit: '2' }]])
  add('page ' + kind + ' ' + JSON.stringify(query), api => api.catalogPage(kind, query));
export function capture(api) {
  const out = {};
  for (const [label, fn] of cases) {
    try { out[label] = { ok: JSON.parse(JSON.stringify(fn(api))) }; }
    catch (error) { out[label] = { error: error.code ?? String(error), status: error.status, message: error.message }; }
  }
  return out;
}
