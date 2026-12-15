import { createHmac, randomUUID } from 'node:crypto';
import { transaction } from '../transaction.mjs';
import { ServiceError, unavailable } from '../../errors.mjs';
import { kindModule } from '../../integrations/travel/kinds/index.mjs';
import { cancellationStatus, validCancellationTerms, withoutPassedDeadline } from '../../integrations/travel/shared/cancellation.mjs';
import { offerExpiryMs } from '../../integrations/travel/shared/time.mjs';
import { domainProviders, providerCall } from '../providers.mjs';
import { assertOfferNotStarted } from '../../validation/requests.mjs';
import { idempotencyKey } from '../../validation/schema.mjs';
import { writeKindRecord } from './kind-records.mjs';
import {
  PAYMENT_METHOD_FIELD, enqueue, forgetPaymentMethod, forgetTravelerDetails, getBooking, recordHistory, refundedTotal, requireId, transition,
} from './store.mjs';
import { acceptedTotal, anyKindNameRule, cleanEmail, cleanName, paymentMethodRef, travelerName } from './validation.mjs';
import { checkoutAuthorizationKey, isStepUpClientSecret, paymentMethodPolicy, stepUpBookingId } from './payment-methods.mjs';
import { publicSupplierReferences } from './supplier-references.mjs';
import {
  SUPPLIER_TRAVELERS_FIELD, leadTravelerName, parseContactPhone, parseTravelers, publicRequirements, quoteTravelerRequirements,
  supplierTravelersValue,
} from './traveler-details.mjs';

// `decryptField` is passed only for the owner's single-trip views (trip, receipt, purchase and cancel responses): they
// add the passenger name and the supplier's references. List rows carry neither.
async function tripPayload(connection, booking, decryptField) {
  const settled = await refundedTotal(connection, booking.id);
  const { rows: [refund] } = await connection.query(
    `SELECT status FROM travel_refunds WHERE booking_id=$1
     ORDER BY CASE WHEN status IN ('pending','review') THEN 0 ELSE 1 END, created_at DESC LIMIT 1`, [booking.id]);
  // What the supplier declared it needs at checkout is not part of the booked trip.
  const { travelerRequirements: _requirements, ...offerDetails } = booking.offer.details ?? {};
  const details = { ...offerDetails, capabilities: booking.offer.capabilities };
  if (booking.traveler_fields?.passengerName && decryptField) {
    details.passengerName = await decryptField({
      recordId: booking.id, field: 'passengerName', envelope: booking.traveler_fields.passengerName,
    });
  }
  if (refund) details.refundStatus = refund.status === 'review' ? 'pending' : refund.status;
  return {
    id: booking.id, kind: booking.kind, title: booking.offer.title, status: booking.status,
    supplierStatus: booking.supplier_state, paymentStatus: booking.payment_state, riskStatus: booking.risk_state,
    version: booking.version, terms: booking.offer.terms, currency: booking.currency,
    totalMinor: booking.total_minor, refundedMinor: settled, details,
    ...(decryptField ? withReferences(booking) : {}),
  };
}

function withReferences(booking) {
  const supplierReferences = publicSupplierReferences(booking);
  return supplierReferences ? { supplierReferences } : {};
}

function makeQuoteResponse(quote, offer, cancellation) {
  const travelerRequirements = publicRequirements(offer);
  return {
    id: quote.id, offerId: offer.id, totalMinor: offer.totalMinor, currency: offer.currency,
    expiresAt: quote.expires_at.toISOString(), terms: offer.terms,
    ...(cancellation ? { details: { cancellation } } : {}),
    ...(travelerRequirements ? { travelerRequirements } : {}),
  };
}

/** How long a quote waits for the supplier's cancellation terms before it is returned without details.cancellation. */
export const quoteCancellationMs = 1500;

/**
 * The cancellation tier in force at `now` for a quoted offer (Quote.details.cancellation), from the supplier's own
 * terms, the same rule as Trip.details.cancellation. A nonrefundable rate is tier none. Best effort: an adapter
 * without cancellation terms, a supplier error or no answer within quoteCancellationMs leaves it out (never invented).
 */
async function quotedCancellation(providers, offer, now) {
  if (!offer?.capabilities?.includes('cancel')) return cancellationStatus(offer, null, now);
  const controller = new AbortController();
  let timer;
  try {
    const { travel } = providers;
    if (typeof travel.quoteCancellation !== 'function') return undefined;
    const late = new Promise(resolve => {
      timer = setTimeout(() => {
        controller.abort(new DOMException('The supplier did not answer in time.', 'TimeoutError'));
        resolve(undefined);
      }, quoteCancellationMs);
    });
    const terms = await Promise.race([
      providerCall('travel', () => travel.quoteCancellation(offer, { now, signal: controller.signal })), late]);
    if (!validCancellationTerms(terms, offer.currency)) return undefined;
    return cancellationStatus(offer, terms, now);
  } catch {
    return undefined;
  } finally {
    clearTimeout(timer);
  }
}

/**
 * A quote's expiry: its usual lifetime, but never past the end of the cancellation tier it shows (the free or fee
 * deadline, or a car's pick-up). Like a cancellation quote (servicing), a quote issued 10 minutes before a car's free
 * deadline expires at that deadline, so it cannot be bought under a "Free cancellation until" promise that has passed;
 * a fresh quote then shows the late tier. Deadlines that are absent, unreadable or not after `now` are ignored.
 * @param {number} usualEnd epoch ms
 * @param {Date} now
 * @param {Array<string|undefined>} deadlines ISO instants
 */
export function quoteExpiry(usualEnd, now, deadlines) {
  let end = usualEnd;
  for (const value of deadlines) {
    const at = typeof value === 'string' ? Date.parse(value) : NaN;
    if (Number.isFinite(at) && at > now.getTime() && at < end) end = at;
  }
  return end;
}

function requireValidQuote(offer, expiresAt, now) {
  if (!(expiresAt > now && offerExpiryMs(offer.details?.expiresAt) > now.getTime())) {
    throw new ServiceError('QUOTE_EXPIRED', 409, 'This quote expired. Request a new total.');
  }
}

// Request fingerprints before the payment port hashed the decoded payment fixture here; only 'success' was stored.
const legacyPaymentSlot = 'success';

const stepUpRequired = () => new ServiceError('PAYMENT_STEP_UP_REQUIRED', 402, 'Complete the mock payment verification and retry.');
// A step-up the payer's client completes on the provider's own intent (Stripe handleNextAction), then resubmits the same
// purchase under the same Idempotency-Key. The client secret goes only into the response envelope (Error.error.clientSecret).
const cardStepUpRequired = clientSecret => new ServiceError('PAYMENT_STEP_UP_REQUIRED', 402, 'Complete the card verification and retry.', { clientSecret });
const stripeReferenceRefused = () => new ServiceError('INVALID_PAYMENT_TOKEN', 400, 'Enter your card details again.');
const paymentDeclined = () => new ServiceError('PAYMENT_DECLINED', 402, 'Payment was declined. You can try again.');
const providerUnavailable = () => new ServiceError('PROVIDER_UNAVAILABLE', 503, 'The provider is temporarily unavailable.');

const riskRank = Object.freeze({ allow: 0, hold: 1, decline: 2 });

/** The risk decision for a purchase. An unavailable risk service holds the booking for review. */
async function assessRisk(security, request) {
  let risk;
  try {
    risk = await security.evaluateRisk(request);
  } catch (error) {
    if (error.code !== 'RISK_UNAVAILABLE') throw error;
    risk = { decision: 'hold', reason: 'RISK_UNAVAILABLE' };
  }
  if (!Object.hasOwn(riskRank, risk?.decision)) {
    throw new ServiceError('RISK_UNAVAILABLE', 503, 'Review is temporarily unavailable.');
  }
  return risk;
}

/**
 * Asks the payment provider whether the method can pay this amount for this booking, before risk and before any
 * authorization. Every purchase is checked, so a declined, unverified or unknown method is refused at checkout
 * whatever the risk decision. Returns the reference to authorize (the provider may issue a reusable one).
 */
async function verifyPaymentMethod(providers, binding, paymentMethod, now) {
  const check = await providerCall('payments', async () => {
    const { payments } = providers;
    // Optional on the port for registration; checkout fails closed without it.
    if (typeof payments.verifyPaymentMethod !== 'function') throw providerUnavailable();
    return payments.verifyPaymentMethod({ paymentMethodRef: paymentMethod, ...binding }, { now });
  });
  if (check?.status === 'declined') throw paymentDeclined();
  if (check?.status === 'action_required') throw stepUpRequired();
  if (check?.status !== 'usable') throw providerUnavailable();
  if (check.methodRef === undefined) return paymentMethod;
  try {
    return paymentMethodRef(check.methodRef);
  } catch {
    throw providerUnavailable();
  }
}

/**
 * Releases an authorization whose booking was not committed (or was committed without needing it). Best effort:
 * the authorization also lapses on its own, and the error the traveler sees is the original one.
 */
async function releaseAuthorization(payments, bookingId) {
  try {
    await payments.void({ bookingId });
  } catch {
    // The provider lets an unused authorization expire.
  }
}

/**
 * Authorizes the exact quoted amount for a pre-generated booking id, outside any database transaction.
 * 'authorized': the provider confirmed the bound amount. 'uncertain': the outcome is unknown (a lost response);
 * the booking is recorded as a pending operation and the order worker reconciles it by booking id before
 * fulfilment. Any other result releases what may exist and refuses the purchase, except a step-up the payer's client
 * completes itself (policy.resumesStepUp with a client secret): that intent is kept for the resubmission.
 * @param {import('./payment-methods.mjs').PaymentMethodPolicy} policy
 * @returns {Promise<{status:'authorized', ref?: string} | {status:'uncertain'}>}
 */
async function authorizeAtCheckout(providers, binding, paymentMethod, now, policy) {
  const idempotencyKey = checkoutAuthorizationKey(policy, binding.bookingId, paymentMethod);
  const request = { ...binding, paymentMethodRef: paymentMethod,
    ...(idempotencyKey === undefined ? {} : { idempotencyKey }) };
  let intent;
  try {
    intent = await providerCall('payments', () => providers.payments.authorize(request, { now }));
  } catch (error) {
    // A ServiceError carries its disposition (domainError); anything else from a mutating call is an unknown outcome.
    if (error?.disposition === 'reconcile' || !(error instanceof ServiceError)) return { status: 'uncertain' };
    await releaseAuthorization(providers.payments, binding.bookingId);
    throw error;
  }
  const bound = intent?.bookingId === binding.bookingId && intent.amountMinor === binding.amountMinor &&
    intent.currency === binding.currency && typeof intent.providerRef === 'string' && intent.providerRef.trim().length > 0;
  if (bound && intent.status === 'authorized') {
    return { status: 'authorized', ref: policy.provider === 'stripe' ? intent.providerRef : undefined };
  }
  if (bound && policy.resumesStepUp && intent.status === 'action_required' && isStepUpClientSecret(intent.clientSecret) &&
      intent.clientSecret.startsWith(intent.providerRef + '_secret_')) {
    throw cardStepUpRequired(intent.clientSecret);
  }
  await releaseAuthorization(providers.payments, binding.bookingId);
  if (!policy.resumesStepUp && intent?.status === 'action_required') throw stepUpRequired();
  throw providerUnavailable();
}

/**
 * @param {import('pg').Pool} database
 * @param {object} security
 * @param {object} config result of loadConfig(); idempotencyKey keys the stored purchase key, and the
 *   environment and providers select the adapters through the provider registry
 * @param {{travel?: object, payments?: object}} [adapters] port implementations to use instead of the registry
 */
export function bookingsService(database, security, config, adapters = {}) {
  const { idempotencyKey: idempotencySecret } = config;
  const providers = domainProviders(config, database, adapters);
  const policy = paymentMethodPolicy(config);
  // A supplier call or a wait for an account lock can span a deadline.
  // Use the service clock without moving the request time backwards.
  const currentTime = start => {
    const value = config.now?.() ?? start;
    return value < start ? start : value;
  };

  async function trip(ownerId, bookingId) {
    const booking = await getBooking(database, bookingId, ownerId);
    return tripPayload(database, booking, security.decryptField);
  }

  const service = {
    trip,
    async list(ownerId, cursor, pageSize) {
      const limit = Number(pageSize ?? 20);
      if (!Number.isInteger(limit) || limit < 1 || limit > 50) {
        throw new ServiceError('INVALID_PAGE', 400, 'Enter a page size from 1 to 50.');
      }
      const previous = cursor == null ? null : await getBooking(database, cursor, ownerId);
      const { rows } = await database.query(
        `SELECT * FROM travel_bookings WHERE owner_id=$1 AND
         ($2::timestamptz IS NULL OR (created_at,id) < ($2::timestamptz,$3::uuid))
         ORDER BY created_at DESC,id DESC LIMIT $4`,
        [ownerId, previous?.created_at ?? null, previous?.id ?? null, limit + 1]);
      return {
        items: await Promise.all(rows.slice(0, limit).map(row => tripPayload(database, row))),
        nextCursor: rows.length > limit ? rows[limit - 1].id : null,
      };
    },
    // The HTTP route requires dates (validation/requests.mjs quoteBody). Internal fixture tooling may still
    // quote an offer's sample dates; a date the caller did choose must not have passed in the offer's zone.
    async quote(ownerId, body, now) {
      // A free-cancellation deadline that has already passed is not stored or shown (the tier is late or none then).
      const offer = withoutPassedDeadline(await providerCall('travel', async () => {
        const { travel } = providers;
        return travel.reprice(await travel.getOffer(body.offerId, body, { now }));
      }), now);
      if (body.startDate !== undefined) assertOfferNotStarted(offer, now);
      const scenario = offer.scenario ?? 'standard';
      const milliseconds = scenario === 'rate_changes_then_expires' ? 45_000 : 15 * 60_000;
      const cancellation = await quotedCancellation(providers, offer, now);
      const end = quoteExpiry(now.getTime() + milliseconds, now,
        [cancellation?.deadlineAt, offer.details?.cancellationDeadlineAt]);
      const expiresAt = new Date(Math.min(end, offerExpiryMs(offer.details?.expiresAt)));
      requireValidQuote(offer, expiresAt, currentTime(now));
      const { rows: [quote] } = await database.query(
        'INSERT INTO travel_quotes(id,owner_id,offer_id,offer,scenario,expires_at,kind) VALUES($1,$2,$3,$4,$5,$6,$7) RETURNING *',
        [randomUUID(), ownerId, offer.id, offer, scenario, expiresAt, offer.kind]);
      return makeQuoteResponse(quote, offer, cancellation);
    },
    // Purchase in three short steps so no database connection or lock is held across a provider call:
    //   1. validate (owner lock, idempotency replay, quote checks) in one short transaction;
    //   2. verify the payment method with the provider for every purchase, assess risk, and authorize the exact
    //      quoted amount for a pre-generated booking id only when risk allows it (outside any transaction);
    //   3. record the outcome in a second short transaction that repeats the checks under the owner lock and
    //      re-assesses risk (the stricter decision wins). An authorization the recorded booking does not use, or
    //      one whose booking failed to commit, is voided.
    async purchase(ownerId, body, requestKey, now) {
      // The quote id and the purchase key are refused first: without them there is nothing to look up.
      requireId(body.quoteId);
      idempotencyKey(requestKey);
      const storedKey = createHmac('sha256', idempotencySecret).update('key:' + requestKey).digest('hex');
      // PM decision 23: a purchase key that already has a booking is answered before the traveler fields are refused.
      // A field refusal is kept here and raised only when the key has no booking (validation errors unchanged); with a
      // booking, a request whose fields do not clean is not the same request, so it conflicts (409) and never reads
      // as a 400 the client would fix and resend under the key that already bought.
      let fieldError = null;
      let paymentMethod, passengerName, contactEmail, contactPhone, travelers;
      try {
        acceptedTotal(body.acceptedTotalMinor);
        paymentMethod = paymentMethodRef(body.paymentToken);
        // The mode decides the references: Stripe mode takes only Stripe client references (mock mode leaves the
        // decision to the mock adapter, which takes only its fixtures).
        if (!policy.accepts(paymentMethod)) throw stripeReferenceRefused();
        passengerName = cleanName(body.passengerName, anyKindNameRule);
        contactEmail = cleanEmail(body.contactEmail);
        // Contract v1.2.6: the details a supplier needs. Their shape is checked here; whether the quote needs them is
        // checked once the quote is read.
        travelers = parseTravelers(body.travelers);
        contactPhone = parseContactPhone(body.contactPhone);
      } catch (error) {
        if (!(error instanceof ServiceError)) throw error;
        fieldError = error;
      }
      // The payment method is not part of the request identity: a replay never verifies or authorizes again, and a
      // client that completed verification may retry a lost response with another reference
      // (tok_mock_step_up_complete, then tok_mock_success after a reload). The slot that held the decoded fixture
      // keeps the only value ever stored ('success'), so purchases accepted before the payment port still replay.
      // The formula and the stored values are unchanged, so every booking recorded earlier still replays.
      // Traveler details (v1.2.6) join the identity only when sent, so every fingerprint stored before them still replays.
      const details = travelers !== undefined || contactPhone !== undefined ? [contactPhone ?? null, travelers ?? null] : [];
      const fingerprint = fieldError ? null : createHmac('sha256', idempotencySecret)
        .update(JSON.stringify([ownerId, body.quoteId, body.acceptedTotalMinor, legacyPaymentSlot, passengerName, contactEmail, ...details]))
        .digest('hex');
      const ownerLock = connection => connection.query('SELECT pg_advisory_xact_lock(hashtextextended($1, 0))',
        [JSON.stringify(['booking-owner', ownerId])]);
      async function priorBooking(connection) {
        const prior = await connection.query(
          'SELECT id,request_fingerprint FROM travel_bookings WHERE owner_id=$1 AND idempotency_key=$2', [ownerId, storedKey]);
        if (!prior.rowCount) return null;
        if (fieldError || prior.rows[0].request_fingerprint !== fingerprint) {
          throw new ServiceError('IDEMPOTENCY_CONFLICT', 409, 'This purchase key already belongs to a different request.');
        }
        return prior.rows[0].id;
      }
      async function lockedQuote(connection) {
        const { rows: [quote] } = await connection.query(
          'SELECT * FROM travel_quotes WHERE id=$1 AND owner_id=$2 FOR UPDATE', [body.quoteId, ownerId]);
        if (!quote) throw unavailable();
        return quote;
      }
      async function assertUnused(connection, quote) {
        const consumed = await connection.query('SELECT 1 FROM travel_bookings WHERE quote_id=$1', [quote.id]);
        if (consumed.rowCount) throw new ServiceError('QUOTE_USED', 409, 'This quote already belongs to a booking. Check My Trips.');
      }

      // 1. Validate.
      const checked = await transaction(database, async connection => {
        await ownerLock(connection);
        const replay = await priorBooking(connection);
        if (replay) return { replay };
        // No booking under this key: the traveler-field refusal stands as before (nothing is read or stored).
        if (fieldError) throw fieldError;
        const quote = await lockedQuote(connection);
        const module = kindModule(quote.offer.kind);
        travelerName(passengerName, module);
        const requirements = quoteTravelerRequirements(quote.offer, { travelers, contactEmail, contactPhone });
        requireValidQuote(quote.offer, quote.expires_at, currentTime(now));
        // A car whose pickup instant passed after it was quoted cannot be bought.
        module.assertNotStarted?.(quote.offer.details, now);
        if (quote.offer.totalMinor !== body.acceptedTotalMinor) {
          throw new ServiceError('PRICE_CHANGED', 409, 'Review and accept the latest total.');
        }
        await assertUnused(connection, quote);
        return { quote, module, requirements };
      });
      if (checked.replay) return trip(ownerId, checked.replay);
      const { quote, module, requirements } = checked;
      // The lead traveler names the trip when the supplier's details were asked for instead of passengerName.
      const storedName = passengerName ?? (requirements ? leadTravelerName(travelers) : undefined);

      // 2. Verify, assess, authorize. The booking id is fixed here and binds every provider call. Where the payer's
      // client completes a step-up itself, the id comes from the traveler and the purchase key, so the resubmission
      // under the same key reaches the intent the step-up was completed on (payment-methods.mjs stepUpBookingId).
      const id = policy.resumesStepUp ? stepUpBookingId(idempotencySecret, ownerId, storedKey) : randomUUID();
      const binding = { bookingId: id, amountMinor: quote.offer.totalMinor, currency: quote.offer.currency };
      const verifiedMethod = await verifyPaymentMethod(providers, binding, paymentMethod, now);
      const riskRequest = {
        ownerId, bookingId: id, kind: quote.offer.kind, totalMinor: quote.offer.totalMinor, scenario: quote.scenario, now, config,
      };
      const firstRisk = await assessRisk(security, { ...riskRequest, connection: database });
      // Only a risk-allowed purchase is authorized now; a held booking is authorized by the order worker after release,
      // with the method verified here, and a declined one never is.
      const authorizingAt = currentTime(now);
      requireValidQuote(quote.offer, quote.expires_at, authorizingAt);
      const authorization = firstRisk.decision === 'allow' ? await authorizeAtCheckout(providers, binding, verifiedMethod, authorizingAt, policy) : { status: 'none' };

      // 3. Record.
      let recorded;
      try {
        recorded = await transaction(database, async connection => {
          await ownerLock(connection);
          const replay = await priorBooking(connection);
          if (replay) return { replay };
          const current = await lockedQuote(connection);
          if (current.offer.totalMinor !== binding.amountMinor || current.offer.currency !== binding.currency) {
            throw new ServiceError('PRICE_CHANGED', 409, 'Review and accept the latest total.');
          }
          await assertUnused(connection, current);
          // Re-assessed under the owner lock so concurrent purchases still count toward velocity; the stricter wins.
          const secondRisk = await assessRisk(security, { ...riskRequest, connection });
          const risk = riskRank[secondRisk.decision] > riskRank[firstRisk.decision] ? secondRisk : firstRisk;
          const allowed = risk.decision === 'allow';
          const travelerFields = {};
          if (storedName) {
            travelerFields.passengerName = await security.encryptField({ recordId: id, field: 'passengerName', value: storedName });
          }
          if (contactEmail) {
            travelerFields.contactEmail = await security.encryptField({ recordId: id, field: 'contactEmail', value: contactEmail });
          }
          // The supplier's traveler details, envelope-encrypted and kept only until the supplier has the booking. A
          // declined purchase is never fulfilled, so nothing is kept for it.
          if (requirements && risk.decision !== 'decline') {
            travelerFields[SUPPLIER_TRAVELERS_FIELD] = await security.encryptField({
              recordId: id, field: SUPPLIER_TRAVELERS_FIELD, value: supplierTravelersValue(travelers, { contactEmail, contactPhone }) });
          }
          // The verified method is kept only while the worker may still authorize it.
          if (risk.decision === 'hold' || (allowed && authorization.status === 'uncertain')) {
            travelerFields[PAYMENT_METHOD_FIELD] = await security.encryptField({ recordId: id, field: PAYMENT_METHOD_FIELD, value: verifiedMethod });
          }
          const status = { allow: 'pending', hold: 'held', decline: 'declined' }[risk.decision];
          // The trip reports what the provider confirmed at checkout: an allowed purchase whose bound authorization was
          // confirmed is 'authorized' from the first response on. An unknown outcome stays 'not_started' until the
          // worker reconciles it by lookup, and a held or declined purchase was never authorized.
          const paymentState = allowed && authorization.status === 'authorized' ? 'authorized' : 'not_started';
          const { rows: [booking] } = await connection.query(
            `INSERT INTO travel_bookings
             (id,owner_id,quote_id,idempotency_key,request_fingerprint,kind,offer,scenario,total_minor,currency,payment_fixture,
              traveler_fields,passenger_count,status,risk_state,created_at,payment_state,stripe_intent_ref)
             VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18) RETURNING *`,
            [id, ownerId, current.id, storedKey, fingerprint, current.offer.kind, current.offer, current.scenario, current.offer.totalMinor,
              // payment_fixture predates the payment port and only ever stored 'success'; the provider now decides the outcome.
              current.offer.currency, 'success', Object.keys(travelerFields).length ? travelerFields : null,
              module.partySize(current.offer.details), status, risk.decision, now, paymentState, allowed ? authorization.ref ?? null : null]);
          await writeKindRecord(connection, booking, now);
          await recordHistory(connection, booking, 'PURCHASE_ACCEPTED', now);
          // A lost authorization response is a pending operation: the worker looks the payment up by booking id first.
          if (allowed && authorization.status === 'uncertain') await recordHistory(connection, booking, 'PAYMENT_OUTCOME_UNKNOWN', now);
          if (risk.decision === 'hold') await security.recordRiskHold?.(connection, {booking, reason: risk.reason, now});
          await security.writeAudit(connection, {
            actorId: ownerId, role: 'traveler', action: 'booking_purchase', objectId: id, reasonCode: risk.reason,
            outcome: risk.decision, now,
          });
          if (allowed) await enqueue(connection, id, 'fulfill', new Date(now.getTime() + module.fulfillDelayMs));
          return { id, allowed };
        });
      } catch (error) {
        // With a key-derived id, a duplicate-key failure means the same purchase committed under this id: its intent is
        // that booking's, so it is never released here.
        const committedElsewhere = policy.resumesStepUp && error?.code === '23505';
        if (authorization.status !== 'none' && !committedElsewhere) await releaseAuthorization(providers.payments, id);
        throw error;
      }
      // A concurrent duplicate committed first, or risk tightened after authorizing: this authorization is unused. With a
      // key-derived id the duplicate shares the booking id and, for the same card, the very intent the committed booking
      // holds, so a replay releases nothing (another card's extra hold lapses on its own).
      const unused = recorded.replay ? !policy.resumesStepUp : !recorded.allowed;
      if (authorization.status !== 'none' && unused) await releaseAuthorization(providers.payments, id);
      return trip(ownerId, recorded.replay ?? recorded.id);
    },
    async resolveRisk(connection, { bookingId, version, decision, now }) {
      const booking = await getBooking(connection, bookingId, null, true);
      if (booking.version !== version || booking.status !== 'held') {
        throw new ServiceError('STALE_REQUEST', 409, 'The hold has already changed.');
      }
      if (decision === 'decline') {
        await forgetPaymentMethod(connection, booking.id);
        await forgetTravelerDetails(connection, booking.id);
        return transition(connection, booking, { status: 'declined', risk: 'decline' }, 'RISK_DECLINED', now);
      }
      if (decision !== 'release') throw new ServiceError('INVALID_DECISION', 400);
      const { rows: [quote] } = await connection.query('SELECT expires_at FROM travel_quotes WHERE id=$1', [booking.quote_id]);
      if (quote.expires_at <= now || offerExpiryMs(booking.offer.details?.expiresAt) <= +now) {
        await forgetPaymentMethod(connection, booking.id);
        await forgetTravelerDetails(connection, booking.id);
        return transition(connection, booking, { status: 'recovery_required', risk: 'allow' }, 'QUOTE_EXPIRED_AFTER_REVIEW', now);
      }
      // The order worker authorizes the method verified at checkout; a booking without one is never authorized.
      const changed = await transition(connection, booking, { status: 'pending', risk: 'allow' }, 'RISK_RELEASED', now);
      await enqueue(connection, booking.id, 'fulfill', now);
      return changed;
    },
  };
  // Servicing shares these adapters. Not enumerable, so spreading the service into route deps leaves it out.
  Object.defineProperty(service, 'providers', { value: providers, enumerable: false });
  return service;
}
