import { ServiceError } from '../errors.mjs';
import { strictFields } from '../validation/schema.mjs';
import { rentalService } from '../modules/rentals/service.mjs';
import { travelCapabilities } from '../config/travel-profile.mjs';

export function rentalRoutes({ config,database,security,bookings }) {
  return async ({request,method,path,body,now})=>{
    const cancel=/^\/v1\/rentals\/([^/]+)\/cancel$/.exec(path);
    const list=method==='GET' && path==='/v1/rentals';
    if (!list && !(method==='POST' && (cancel || path==='/v1/rentals' || path==='/v1/rental-quotes'))) return null;
    const owner=await security.authenticate({request,database,audience:'traveler',now});
    if (!list) strictFields(body,cancel?[]:path==='/v1/rental-quotes'?['rateKey']:['quoteId','driver','acceptedTotalMinor','currency']);
    if (!travelCapabilities(config,bookings?.providers?.travel).counterRentals)
      throw new ServiceError('NOT_SUPPORTED',409,'Car reservations are unavailable.');
    const service=rentalService(database,security,config,bookings.providers.travel.rentals);
    if (list) return {status:200,body:await service.list(owner.id)};
    if (cancel) return {status:200,body:await service.cancel(owner.id,cancel[1])};
    if (path==='/v1/rental-quotes') return {status:201,body:await service.quote(owner.id,body.rateKey,now)};
    return {status:200,body:await service.reserve(owner.id,body,now)};
  };
}
