// Pay-at-counter only. Card-guarantee and prepaid rates need Duffel's own card flow.
// https://duffel.com/docs/api/v2/cars-quotes and /cars-bookings
import { ProviderRejectedError, ProviderUncertainError } from '../errors.mjs';

const reject = () => new ProviderRejectedError('SUPPLIER_REJECTED', {provider:'duffel', operation:'reprice'});
const safe = value => typeof value === 'string' && value.length <= 2048 && !/[\u0000-\u0008]/.test(value) ? value : '';
const place = point => [point?.name, point?.address?.line_one, point?.address?.city_name, point?.address?.postal_code,
  point?.address?.country_code, point?.phone_number].map(safe).filter(Boolean).join(', ');

export function finalRentalQuote(q, rate, toMinor) {
  const { pickupDate, dropoffDate, age, residence } = rate.search;
  const totalMinor = toMinor(q?.total_amount,q?.total_currency);
  if (!/^qut_[a-zA-Z0-9]+$/.test(q?.id) || q.rate_id !== rate.provider_rate || q.payment_type !== 'postpaid' ||
      q.live_mode !== false || !totalMinor || q.pickup_date !== pickupDate || q.dropoff_date !== dropoffDate ||
      !/^10:00(:00)?$/.test(q.pickup_time) || !/^10:00(:00)?$/.test(q.dropoff_time) ||
      !safe(q.car?.name).trim() || !safe(q.supplier?.name).trim() || !safe(q.pickup_location?.name).trim() ||
      !safe(q.dropoff_location?.name).trim() || !Array.isArray(q.conditions) || !q.conditions.length ||
      toMinor(q.base_amount,q.base_currency) === undefined) throw reject();
  // Only same-counter searches are supported. A moved return desk or
  // conflicting supplier location cannot silently turn this into a one-way.
  if (q.pickup_location.name.trim()!==q.dropoff_location.name.trim() ||
      (q.pickup_location.id && q.dropoff_location.id !== q.pickup_location.id)) throw reject();
  const notes = [...q.conditions, ...(q.privacy_policies ?? [])].map(item => {
    if (!safe(item?.text).trim()) throw reject();
    return [safe(item.title),item.text].filter(Boolean).join(' · ');
  });
  const charges = (q.charges ?? []).map(item => {
    if (toMinor(item?.amount,item?.currency) === undefined || !safe(item.description).trim()) throw reject();
    return [item.description,item.currency,item.amount].join(' ');
  });
  const distance = q.mileage?.type === 'unlimited' ? 'Unlimited mileage' :
    q.mileage?.limit && safe(q.mileage.unit) ? [q.mileage.limit,q.mileage.unit,'included'].join(' ') : '';
  const seats = Number.isInteger(q.car.max_passengers) && q.car.max_passengers > 0 ? q.car.max_passengers+' seats' : '';
  const specs = [safe(q.car.category),safe(q.car.transmission),seats,distance].filter(Boolean).join(' · ');
  const rules=q.conditions.filter(item=>safe(item.title).trim().toLowerCase()==='cancellation policy');
  return { providerQuote:q.id, summary:{
    vehicle:q.car.name, supplier:q.supplier.name, pickupDate,dropoffDate,age,residence,
    currency:q.total_currency,totalMinor,location:place(q.pickup_location),
    terms:[`Return · ${place(q.dropoff_location)}`,...(specs?[specs]:[]),
      `Base · ${q.base_currency} ${q.base_amount}`, ...charges, ...notes],
    freeCancellation:rules.length===1 && /^free cancellation\.?$/i.test(rules[0].text.trim()),
  }};
}

export function rentalResult(raw, id, quoteId, expectedRef) {
  if (!raw || raw.live_mode !== false || raw.metadata?.djl_booking_id !== id || raw.quote_id !== quoteId ||
      !/^boo_[a-zA-Z0-9]+$/.test(raw.id) || (expectedRef && expectedRef !== raw.id) || raw.payment_type !== 'postpaid') {
    throw new ProviderUncertainError({provider:'duffel',operation:'create'});
  }
  const status = ['confirmed','cancelled','failed'].includes(raw.status) ? raw.status : 'pending';
  return { status, ref:raw.id, confirmation:safe(raw.reference) || null, confirmedAt:raw.confirmed_at ?? null };
}

export function rentalOperations({call,pages,toMinor,mode}) {
  return {
    async quote(rate) {
      if (mode !== 'sandbox') throw reject();
      const res = await call('reprice',{method:'POST',path:'/cars/quotes',body:{rate_id:rate.provider_rate}});
      return finalRentalQuote(res?.data,rate,toMinor);
    },
    async reserve(row, driver) {
      if (mode !== 'sandbox') throw reject();
      const res = await call('create',{method:'POST',path:'/cars/bookings',timeoutMs:130000,
        body:{quote_id:row.provider_quote,metadata:{djl_booking_id:row.id},driver}});
      return rentalResult(res?.data,row.id,row.provider_quote);
    },
    async lookup(row) {
      if (mode !== 'sandbox') throw reject();
      if (row.provider_booking) {
        const res=await call('lookup',{path:'/cars/bookings/'+encodeURIComponent(row.provider_booking)});
        return rentalResult(res?.data,row.id,row.provider_quote,row.provider_booking);
      }
      for await (const page of pages('/cars/bookings?limit=50')) {
        const match = page.find(item=>item.metadata?.djl_booking_id===row.id);
        if (match) return rentalResult(match,row.id,row.provider_quote);
      }
      return null;
    },
    async cancel(row) {
      if (mode !== 'sandbox' || !row.quote.freeCancellation || !row.provider_booking) throw reject();
      const res=await call('cancel',{method:'POST',path:'/cars/bookings/'+encodeURIComponent(row.provider_booking)+'/actions/cancel',body:{}});
      return rentalResult(res?.data,row.id,row.provider_quote,row.provider_booking);
    },
  };
}
