export * from './core.mjs';
export {validateRefundAuthority} from './staff.mjs';
import {identityRoute} from './core.mjs';
import {staffRoute} from './staff.mjs';
import {travelerRoute} from './travelers.mjs';
export async function securityRoute(ctx) {
  if (ctx.path === '/v1/staff' || ctx.path.startsWith('/v1/staff/')) return staffRoute(ctx);
  return (await travelerRoute(ctx)) ?? identityRoute(ctx);
}
