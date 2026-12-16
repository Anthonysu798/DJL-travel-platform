"""Publish the synthetic v1.2 protocol. All amounts use integer minor units.

Run it after any contract change (--check only reports drift), then generate.py to refresh the TypeScript and Dart bindings.
Field limits come from limits.json so the contract, the API and the clients share one source.
"""
import json, sys
from pathlib import Path

root = Path(__file__).parent
limits = json.loads((root/"limits.json").read_text())
string = {"type":"string"}
integer = {"type":"integer"}
boolean = {"type":"boolean"}
obj = {"type":"object","additionalProperties":True}
strs = {"type":"array","items":string}
def ref(name): return {"$ref":"#/components/schemas/"+name}
def model(fields, optional=()):
    return {"type":"object","properties":fields,"required":[k for k in fields if k not in optional],"additionalProperties": False}
def page(name):
    return model({"items":{"type":"array","items":ref(name)},"nextCursor":{"type":["string","null"]}})
def enum(*values): return {"type":"string","enum":list(values)}
def described(schema, text): return {**schema, "description": text}
def bounded(schema, rule, low="min", high="max"):
    out = dict(schema)
    key = ("minLength","maxLength") if schema.get("type") == "string" else ("minimum","maximum")
    if low in rule: out[key[0]] = rule[low]
    if high in rule: out[key[1]] = rule[high]
    return out
money={"type":"integer","minimum":0,"description":"Minor units. All v1 mock offers use USD or CAD, exponent 2."}
minor={"type":"integer","minimum":0}
currency={"type":"string","pattern":"^[A-Z]{3}$"}
local_date={"type":"string","pattern":"^\\d{4}-\\d{2}-\\d{2}$"}
local_time={"type":"string","pattern":"^(?:[01]\\d|2[0-3]):[0-5]\\d$"}
local_datetime={"type":"string","pattern":"^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}$"}
location_code={"type":"string","pattern":"^[A-Za-z]{3}$"}

# Named enums. Clients keep the wire value as a string (an unknown future value must not fail parsing)
# and read it through the generated enum types. x-enum-varnames names values that are not identifiers.
enums={
    "ProductKind":described(enum("hotel","flight","car"),"Product kind. Clients must tolerate kinds added in later minor versions and show a generic row for them."),
    "TripStatus":enum("pending","held","declined","confirmed","ticketed","recovery_required","cancellation_pending","cancelled"),
    "SupplierStatus":enum("not_started","unknown","accepted","unavailable","cancelled"),
    "PaymentStatus":enum("not_started","authorized","captured","voided","refunded","declined"),
    "RiskStatus":enum("allow","hold","decline"),
    "Audience":enum("traveler","staff"),
    "PasskeyPurpose":enum("sign_in","step_up","enroll"),
    "VehicleClass":enum("economy","compact","midsize","fullsize","suv","premium","minivan"),
    "Transmission":enum("automatic","manual"),
    "DriverAgeBand":{**described(enum("21_24","25_69","70_plus"),"Driver age band. The default is 25_69. Under 21 is not offered and no date of birth is collected."),"x-enum-varnames":["age21To24","age25To69","age70Plus"]},
    "MileagePolicy":enum("unlimited","limited"),
    "FuelPolicy":enum("full_to_full"),
    "RentalCounter":enum("in_terminal","shuttle"),
    "RentalSupplier":described(enum("maple_drive","northbound","harbour"),"Synthetic rental company code."),
    "CancellationTier":described(enum("free","fee","late","none"),"Cancellation tier in force at an instant. free: cancelling costs nothing until deadlineAt. fee: the fixed hotel or flight cancellation fee applies until deadlineAt. late: the free window has ended and lateFeeMinor applies until deadlineAt (a car's pick-up). none: the trip cannot be cancelled now (nonrefundable, past the last deadline, or not in a serviceable state)."),
    "TravelerTitle":described(enum("mr","ms","mrs","miss","dr"),"Passenger title as the airline requires it (v1.2.6). Duffel documents these five values."),
    "TravelerGender":{**described(enum("m","f"),"Passenger gender as the airline requires it (v1.2.6): m or f, the only values Duffel's order API documents. Label them for the traveler; never send another value."),"x-enum-varnames":["male","female"]},
    "TravelerDetailField":described(enum("title","givenName","familyName","gender","bornOn"),"A field TravelerRequirements.fields asks for on every Purchase.travelers entry (v1.2.6). Clients must tolerate a value they do not know: send the purchase without it and let the server name the field."),
    "ContactDetailField":described(enum("contactEmail","contactPhone"),"A Purchase contact field the supplier requires (v1.2.6)."),
    "SupplierDocumentType":{**described(enum("e_ticket","voucher"),"Kind of supplier document (v1.2.6). e_ticket: an airline electronic ticket number. voucher: a hotel or rental voucher reference. Show an unknown type with a generic label."),"x-enum-varnames":["eTicket","voucher"]},
    "CheckoutPaymentProvider":described(enum("mock","stripe","unavailable"),"How checkout takes a payment in this deployment (GET /v1/payment-config, v1.2.5). mock: the synthetic tok_mock_ choices. stripe: Stripe card entry with publishableKey; the web sends a ConfirmationToken id (ctoken_), the mobile app a PaymentMethod id (pm_). unavailable: no payment can be taken by this client now. Treat a value this client does not know as unavailable."),
}
kind=ref("ProductKind")
schemas=dict(enums)
schemas.update({
    "Offer":model(dict(id=string,kind=kind,title=string,subtitle=string,currency=currency,totalMinor=money,baseMinor=money,taxMinor=money,propertyFeeMinor=money,unitMinor=money,terms=string,capabilities=strs,details=obj,scenario=string,refundable=boolean),["scenario","refundable"]),
    "Quote":model(dict(id=string,offerId=string,currency=currency,totalMinor=money,expiresAt=string,terms=string,
        details=described(ref("QuoteDetails"),"v1.2.2: details.cancellation (CancellationStatus) is the cancellation tier in force when the quote was issued. Omitted when the supplier's terms cannot be read in time; then show the generic terms text, never a deadline of your own."),
        travelerRequirements=described(ref("TravelerRequirements"),"v1.2.6: the traveler details this quote's supplier needs to book. Omitted when the supplier needs nothing beyond the optional passengerName and contactEmail; then show the usual checkout fields only.")),["details","travelerRequirements"]),
    "QuoteDetails":described(model({"cancellation":ref("CancellationStatus")},["cancellation"]),"Server-computed facts about the quoted offer. Clients render them and compute no cancellation rules."),
    "Trip":model(dict(id=string,kind=kind,title=string,status=string,supplierStatus=string,paymentStatus=string,riskStatus=string,currency=currency,totalMinor=money,refundedMinor=money,version=integer,terms=string,details=obj,
        supplierReferences=described(ref("SupplierReferences"),"v1.2.6, owner only (GET /v1/trips/{id}, GET /v1/trips/{id}/receipt and the purchase and cancel responses; never on GET /v1/trips list rows): the supplier's own references, saved when the supplier confirmed the booking. Omitted until then and when the supplier sent none. Show them on the receipt with a copy action; never put them in a URL, a log or analytics.")),["supplierReferences"]),
    "SupplierReferences":described(model(dict(
        confirmationCode=described(string,"The supplier's booking reference the traveler quotes to the supplier: the airline booking reference (record locator) for a flight, the property's confirmation code for a hotel, the rental company's confirmation for a car. Omitted when the supplier has not sent one."),
        documents=described({"type":"array","items":ref("SupplierDocument")},"Issued documents in the supplier's order: one e_ticket per ticketed passenger for a flight, a voucher for a stay or rental when the supplier issues one. Empty when none were issued.")),["confirmationCode"]),
        "Supplier references for a booked trip (v1.2.6). Synthetic in mock mode."),
    "SupplierDocument":model(dict(type=ref("SupplierDocumentType"),reference=described(string,"The document number: an airline ticket number (13 digits) or a voucher reference."))),
    "TravelerRequirements":described(model(dict(
        travelers=described(bounded(integer,limits["quantity"]),"How many Purchase.travelers entries the purchase must send, in the quote's passenger order."),
        fields=described({"type":"array","items":ref("TravelerDetailField")},"Fields every Purchase.travelers entry must carry. givenName and familyName are always listed."),
        contact=described({"type":"array","items":ref("ContactDetailField")},"Purchase contact fields that become required (contactEmail, contactPhone)."),
        bornOnEarliest=described(local_date,"Sent when fields lists bornOn: the earliest date of birth accepted."),
        bornOnLatest=described(local_date,"Sent when fields lists bornOn: the latest date of birth accepted (every passenger is an adult, 18 or older on the first travel date).")),
        ["bornOnEarliest","bornOnLatest"]),
        "What the quote's supplier needs to book (v1.2.6), computed by the server from the supplier's documented order rules. Hotels never ask for a date of birth. Ask only for what is listed; the server refuses a purchase without it (INVALID_TRAVELER with error.field)."),
    "CancellationQuote":model(dict(id=string,tripId=string,currency=currency,
        feeMinor=described(minor,"Fee withheld if this quote is accepted, in minor units: the tier's fee capped at the trip's remaining refundable balance (refunds already issued or pending are deducted first)."),
        refundMinor=described(minor,"Refund to the original tender: the remaining refundable balance minus feeMinor."),
        expiresAt=described({"type":"string","format":"date-time"},"Absolute UTC instant after which this quote can no longer be accepted (at most five minutes after it was issued, and never after deadlineAt). Cancelling at or after it returns QUOTE_EXPIRED."),
        tier=described(ref("CancellationTier"),"Tier the fee comes from. The server sends only free, fee or late: past the last deadline the request is refused with CANCELLATION_DEADLINE."),
        deadlineAt=described({"type":"string","format":"date-time"},"End of the quoted tier (free deadline, car pickup, or hotel/flight deadline) as an absolute UTC instant."),
        lateFeeMinor=described(minor,"Refundable car rates only: the fee once the free window ends.")),["lateFeeMinor"]),
    "Session":model(dict(token=string,alias=string,role=string,audience=ref("Audience"))),
    "Login":model(dict(alias=string,audience=ref("Audience"))),
})
quantity=bounded(integer,limits["quantity"])
ignored=limits["ignoredQuoteField"]["max"]
flight_only=lambda text: described({"type":"string","maxLength":ignored},text+" Flights only. Other kinds accept a string of at most %d characters and ignore it (the mobile hotel checkout sends the area as destination)."%ignored)
car_only=lambda schema, text: described(schema, text+" Cars only. Other kinds accept a string of at most %d characters and ignore it."%ignored)
schemas["QuoteRequest"]=model({
    "offerId":string,
    "quantity":described(quantity,"Travelers (hotel guests or flight passengers). A car rental has one driver, so cars accept only 1."),
    "startDate":described(local_date,"Required. Local start date: hotel check-in, flight departure or car pickup, not past and at most %d days ahead. For a car it equals pickupDate when both are sent."%limits["bookingHorizonDays"]["max"]),
    "endDate":described(local_date,"Local end date. Required for hotels (check-out) and cars (drop-off, unless dropoffDate is sent); a flight's return date, omitted for one way. For a car it equals dropoffDate when both are sent."),
    "origin":flight_only("Departure airport code."),
    "destination":flight_only("Arrival airport code."),
    "cabin":flight_only("Requested cabin."),
    "pickup":car_only(location_code,"Required for cars: the pickup counter code (YYZ, YVR, YYC, YUL, BZE, JFK, MIA, LHR)."),
    "dropoff":car_only(location_code,"Drop-off counter code in the pickup's country. Omit to return to the pickup counter; a different counter adds the one-way fee."),
    "pickupDate":car_only(local_date,"Pickup date in the pickup zone. startDate is still required and must equal it."),
    "pickupTime":car_only(local_time,"Required for cars: pickup time (HH:MM) in the pickup zone, within counter hours %s-%s, otherwise OUTSIDE_COUNTER_HOURS."%(limits["counterHours"]["open"],limits["counterHours"]["close"])),
    "dropoffDate":car_only(local_date,"Drop-off date in the drop-off zone. Stands in for endDate."),
    "dropoffTime":car_only(local_time,"Required for cars: drop-off time (HH:MM) in the drop-off zone, after pickup and within %d started days."%limits["rentalDays"]["max"]),
    "driverAge":car_only(ref("DriverAgeBand"),"Driver age band; the default is 25_69. Anything else is DRIVER_AGE_UNSUPPORTED."),
},["quantity","endDate","origin","destination","cabin","pickup","dropoff","pickupDate","pickupTime","dropoffDate","dropoffTime","driverAge"])
schemas["QuoteRequest"]["description"]="The server rebuilds and reprices the offer from these values and never trusts a client price. Dates are local calendar dates with no offset and are always required: a quote never falls back to sample dates."
name_rule=limits["passengerName"]; driver_rule=limits["leadDriverName"]
schemas.update({
    "Purchase":model(dict(quoteId=string,paymentToken=described(string,"The payment method reference a client SDK produced; never card data. It must match the deployment's GET /v1/payment-config provider: mock takes the tok_mock_ fixtures only, stripe takes a Stripe ConfirmationToken id (ctoken_, web Payment Element) or PaymentMethod id (pm_, mobile card field) only. Anything else is 400 INVALID_PAYMENT_TOKEN (v1.2.5)."),acceptedTotalMinor=money,
        passengerName=described({"type":"string","minLength":min(name_rule["min"],driver_rule["min"]),"maxLength":max(name_rule["max"],driver_rule["max"])},
            "Lead traveler name. Optional for hotels and flights (%d-%d characters when sent). Required for cars: the lead driver's name as written on their licence, %d-%d characters. No line breaks or hidden characters; otherwise INVALID_TRAVELER."%(name_rule["min"],name_rule["max"],driver_rule["min"],driver_rule["max"])),
        contactEmail=described({"type":"string","maxLength":limits["contactEmail"]["max"]},"Optional booking contact email. Required when Quote.travelerRequirements.contact lists contactEmail."),
        contactPhone=described({"type":"string","minLength":limits["contactPhone"]["min"],"maxLength":limits["contactPhone"]["max"],"pattern":"^\\+[1-9][0-9]{6,14}$"},"v1.2.6: booking contact phone in E.164 form (a plus sign, the country code and the number, digits only, as sent: clients remove spaces, dashes and brackets before sending). Required when Quote.travelerRequirements.contact lists contactPhone; otherwise optional and not stored. Anything else is INVALID_TRAVELER with field contactPhone."),
        travelers=described({"type":"array","items":ref("PurchaseTraveler")},"v1.2.6: one entry per passenger, in order, when Quote.travelerRequirements is present; exactly travelerRequirements.travelers entries (at most %d), each with every field it lists. Omit it for a quote without travelerRequirements (sending it then is INVALID_TRAVELER). A refused value names error.field travelers[<index>].<field>, for example travelers[0].bornOn."%limits["quantity"]["max"])),
        ["passengerName","contactEmail","contactPhone","travelers"]),
    "PurchaseTraveler":described(model(dict(
        title=ref("TravelerTitle"),
        givenName=described(bounded(string,limits["travelerNamePart"]),"Given names as on the passport or ID, %d-%d characters after trimming, no line breaks or hidden characters."%(limits["travelerNamePart"]["min"],limits["travelerNamePart"]["max"])),
        familyName=described(bounded(string,limits["travelerNamePart"]),"Family name as on the passport or ID, same rule as givenName."),
        gender=ref("TravelerGender"),
        bornOn=described(local_date,"Date of birth (YYYY-MM-DD), within TravelerRequirements.bornOnEarliest and bornOnLatest.")),
        ["title","gender","bornOn"]),
        "One passenger or guest for the supplier (v1.2.6). Stored encrypted for the booking and removed once the supplier has the booking; never shown to staff or returned by the API."),
    "Cancel":model(dict(quoteId=string)), "Empty":model({}),
    "OfferPage":page("Offer"),"TripPage":page("Trip"),
    "TravelProfile":enum("mock","sandbox","unavailable"),
    "TravelCapabilities":model(dict(profile=ref("TravelProfile"),flights=boolean,stays=boolean,
        cars=described(boolean,"Bookable car catalog. Never substitutes sandbox counter rates."),
        counterRentals=described(boolean,"Local supplier pay-at-counter reservations only. No prepaid or guaranteed rates."))),
    "PaymentConfig":model(dict(provider=ref("CheckoutPaymentProvider"),publishableKey=described(string,"Sent with provider stripe only: the Stripe publishable key of this deployment's mode (pk_test_ in a sandbox, pk_live_ in live mode). Load Stripe.js or the Stripe mobile SDK with it. Not a secret.")),["publishableKey"]),
    "Error":model({"error":model(dict(code=string,message=string,clientSecret=described(string,"Sent only with 402 PAYMENT_STEP_UP_REQUIRED when the payments provider is stripe (v1.2.5): the PaymentIntent client_secret of this purchase. Complete the step with Stripe's handleNextAction (Stripe.js, or the Stripe mobile SDK) and, when it succeeds, resubmit the same purchase with the same Idempotency-Key and paymentToken. Use it only for that call: never store, log or show it."),field=described(string,"The request field a 4xx validation error refers to, sent whenever the server names one (for example quantity, seats or pickupDate). Car quote date errors name pickupDate or dropoffDate. When the request used startDate or endDate instead, the format, past-date, horizon, matching-date and rental-length checks name those keys, but a drop-off that is not after pickup still names dropoffDate and a pickup instant that has passed still names pickupDate. So map pickupDate and startDate to the pickup date input, and dropoffDate and endDate to the drop-off input. A car purchase whose pickup started after the quote names pickupDate. Map it to an input; never show it as text.")),["field","clientSecret"])})
})
# Car rental offer details (docs/integrations/car-rentals-spec.md). Offer.details stays an open object for
# every kind; for kind car it has exactly these fields, and clients may parse it with CarDetails.
cancellation_fields={
    "lateCancellationFeeMinor":described(minor,"Refundable rates only: the fee charged when cancelling within 24 hours before pickup."),
    "cancellationDeadline":described(local_datetime,"Refundable rates only: end of free cancellation, local wall time in cancellationTimeZone. Omitted from offers and quotes once it has passed (v1.2.2): never show a passed deadline as a promise."),
    "cancellationTimeZone":described(string,"Refundable rates only: IANA zone of cancellationDeadline (the pick-up zone). Show it as a place (\"Toronto time\"), never as the raw id. Omitted with cancellationDeadline."),
    "cancellationDeadlineAt":described({"type":"string","format":"date-time"},"Refundable rates only: end of free cancellation as an absolute UTC instant (24 elapsed hours before pick-up). Omitted with cancellationDeadline once it has passed."),
}
schemas["CarDetails"]=model({
    "pickup":described(location_code,"Pickup counter code."),"dropoff":described(location_code,"Drop-off counter code."),
    "pickupLabel":string,"dropoffLabel":string,
    "pickupLocal":described(local_datetime,"Pickup wall time in pickupZone."),"dropoffLocal":described(local_datetime,"Drop-off wall time in dropoffZone."),
    "pickupZone":described(string,"IANA zone of the pickup counter."),"dropoffZone":described(string,"IANA zone of the drop-off counter."),
    "startDate":described(local_date,"Pickup local date."),"endDate":described(local_date,"Drop-off local date."),
    "rentalDays":described(bounded(integer,limits["rentalDays"]),"Started 24-hour periods between the pickup and drop-off instants."),
    "vehicleClass":ref("VehicleClass"),"vehicleName":described(string,"Example vehicle, for example \"Kia Rio or similar\"."),
    "seats":bounded(integer,{"min":1,"max":limits["carSeats"]["max"]}),"bags":minor,"doors":minor,
    "transmission":ref("Transmission"),"fuelPolicy":ref("FuelPolicy"),"airConditioning":boolean,
    "mileage":ref("MileagePolicy"),
    "includedKm":described({"type":["integer","null"],"minimum":0},"Total included kilometres for a limited-mileage rate; null when unlimited."),
    "extraKmMinor":described(minor,"Charge per kilometre beyond includedKm, paid at the counter in depositCurrency (not the offer currency). Never part of totalMinor."),
    "counter":ref("RentalCounter"),"supplier":described(string,"Rental company display name."),"supplierCode":ref("RentalSupplier"),
    "driverAgeBand":ref("DriverAgeBand"),"drivers":described({"type":"integer","minimum":1,"maximum":1},"Always 1."),
    "depositMinor":described(minor,"Security deposit held at the counter in depositCurrency. Never part of totalMinor and never charged online."),
    "depositCurrency":described(currency,"Currency of every amount paid or held at the counter (depositMinor, extraKmMinor). It can differ from the offer currency: show counter amounts in depositCurrency, never in Offer.currency."),
    "youngDriverFeeMinor":described(minor,"Charged online in the offer currency as part of totalMinor (not at the counter): 2500 per rental day for band 21_24."),
    "oneWayFeeMinor":described(minor,"Charged online in the offer currency as part of totalMinor (not at the counter) when the drop-off counter differs from pickup."),
    "baseMinor":described(minor,"Daily rate times rental days."),"taxMinor":minor,
    "feeMinor":described(minor,"youngDriverFeeMinor plus oneWayFeeMinor. totalMinor = baseMinor + feeMinor + taxMinor."),
    "pickupInstructions":string,
    **cancellation_fields,
    "cancellation":described(ref("CancellationStatus"),"v1.2.2, offer responses only (search results and offer detail): the cancellation tier in force at the request instant, computed by the server from the counter-local pick-up. Inside 24 hours of pick-up a refundable rate is tier late (feeMinor and lateFeeMinor 1500, deadlineAt the pick-up) and the free-cancellation fields above are omitted. Optional: render the generic terms when it is absent."),
},[*cancellation_fields,"cancellation"])
schemas["CarDetails"]["description"]="Offer.details for kind car. A trip's details carry the same fields plus capabilities, passengerName (the lead driver, owner only), refundStatus and cancellation (CancellationStatus). Online amounts (baseMinor, feeMinor with youngDriverFeeMinor and oneWayFeeMinor, taxMinor, the cancellation fees) are in the offer currency and make up totalMinor. Counter amounts (depositMinor, extraKmMinor) are in depositCurrency and are never charged online."
schemas["CancellationStatus"]=model({
    "tier":ref("CancellationTier"),
    "feeMinor":described(minor,"Fee if cancelled now; absent when tier is none. Capped at the trip's remaining refundable balance, so it equals what a cancellation quote at the same instant would charge."),
    "deadlineAt":described({"type":"string","format":"date-time"},"End of the current tier as an absolute UTC instant; absent when tier is none."),
    "lateFeeMinor":described(minor,"Refundable car rates only: the fee once the free window ends. Also sent with tier none."),
},["feeMinor","deadlineAt","lateFeeMinor"])
schemas["CancellationStatus"]["description"]="The cancellation tier in force at an instant, computed by the server; clients render it and compute no rules. Trip.details.cancellation: the tier when the trip was read, sent on GET /v1/trips/{id}, GET /v1/trips/{id}/receipt and POST /v1/trips/{id}/cancel. v1.2.2 adds the same object, with the same rule, to offer details (Offer.details.cancellation on GET /v1/hotels, /v1/flights and /v1/cars results and GET /v1/offers/{id}) and to Quote.details.cancellation, computed for the request instant from the counter-local pick-up (cars) or the property or airline deadline (hotels, flights); on offers and quotes feeMinor is not capped (nothing is refunded yet) and a nonrefundable rate is tier none. Omitted when the supplier's terms cannot be read right now (a supplier error, or no answer within 1.5 seconds: the response is returned on time without it); then show the generic terms, never a passed deadline as a promise. Hide the cancel action for tier none. Once the free deadline has passed the tier is late or none: never show a 'Free cancellation until' step then. For tier late, show that cancelling now costs feeMinor until deadlineAt (the pick-up) instead of the past free-cancellation deadline. Request a cancellation quote before cancelling: only a quote binds the fee. A pending or held trip should not show the tier line until it is confirmed."
paths={}
correlation={"$ref":"#/components/parameters/CorrelationId"}
correlation_header={"X-Correlation-ID":{"$ref":"#/components/headers/CorrelationId"}}
retry_header={"Retry-After":{"$ref":"#/components/headers/RetryAfter"},**correlation_header}
def response(description, schema, headers=correlation_header):
    return {"description":description,"headers":dict(headers),"content":{"application/json":{"schema":ref(schema)}}}
def route(method,path,name,output,input=None,params=(),desc="",secure=True,prefix="/v1",errors=()):
    params=list(params)
    if "{id}" in path: params.append({"in":"path","name":"id","required":True,"schema":string})
    params.append(correlation)
    row={"operationId":name,"description":desc or name,"security":[{"session":[]}] if secure else [],"responses":{}}
    row["parameters"]=params
    if input: row["requestBody"]={"required":True,"content":{"application/json":{"schema":ref(input)}}}
    row["responses"]["2XX"]=response("Success",output)
    for status,description,schema,headers in errors: row["responses"][status]=response(description,schema,headers)
    row["responses"]["default"]=response("Uniform unavailable for inaccessible objects. Retry only transport failures with the same intent. A 429 or 503 may carry Retry-After (for example a provider 503 with a hint); wait that long before retrying.","Error",retry_header)
    paths.setdefault(prefix+path,{})[method.lower()]=row
    return row
def qp(name, schema=string, required=False, desc=None):
    row={"in":"query","name":name,"schema":schema}
    if required: row["required"]=True
    if desc: row["description"]=desc
    return row
def params(names): return [qp(n) for n in names.split()]
rate_limited=("429","Too many attempts from this source (RATE_LIMITED). Wait for Retry-After seconds (default 60) before trying again.","Error",retry_header)
password_throttled=("429","Too many attempts from this source (RATE_LIMITED, Retry-After default 60), or ten consecutive failures locked password sign-in (TOO_MANY_ATTEMPTS, Retry-After is the seconds left on the lock, at most 900). Wait for Retry-After seconds before trying again.","Error",retry_header)
service_busy=("503","Password checks are saturated (SERVICE_BUSY). Retry after Retry-After seconds (default 1) with the same request.","Error",retry_header)
password_disabled=("403","Email and password sign-in is turned off in this environment (PASSWORD_AUTH_DISABLED).","Error",correlation_header)
schemas["Assertion"]=model(dict(challengeId=string,credentialId=string,clientData=string,authenticatorData=string,signature=string,userHandle=string),["userHandle"])
schemas["Login"]["properties"]["proof"]=ref("Assertion")
schemas["PasskeyChallengeRequest"]=model(dict(purpose=ref("PasskeyPurpose"),alias=string,recoveryCode=string),["alias","recoveryCode"])
schemas["PasskeyChallenge"]=model(dict(id=string,challenge=string,rpId=string,credentialId=string,userHandle=string),["credentialId","userHandle"])
schemas["PasskeyEnrollment"]=model(dict(challengeId=string,credentialId=string,clientData=string,attestationObject=string))
route("POST","/session/challenge","passkeyChallenge","PasskeyChallenge","PasskeyChallengeRequest",secure=False,errors=[rate_limited])
route("POST","/session/enroll","enrollPasskey","Empty","PasskeyEnrollment",secure=False)
route("POST","/session","signIn","Session","Login",secure=False,errors=[rate_limited],desc="Local synthetic sign-in for seeded fixture aliases (staff with a passkey assertion). A traveler alias that has a password (a self-created account) is refused with 401 SESSION_UNAVAILABLE, exactly like an unknown alias; use POST /v1/session/password for those accounts.")
password=limits["password"]
schemas["TravelerCredentials"]=model(dict(email={"type":"string","maxLength":limits["accountEmail"]["max"],"format":"email"},password={"type":"string","maxLength":password["rawMax"],"description":"%d to %d characters after NFKC normalization when creating an account."%(password["min"],password["max"])}))
invalid_details=("400","The email or password does not meet the rules (INVALID_DETAILS).","Error",correlation_header)
email_unavailable=("409","The email cannot be used for a new account (EMAIL_UNAVAILABLE).","Error",correlation_header)
password_availability=" Available in the isolated synthetic environment, and in any environment where password sign-in is turned on (config.identity.passwordAuth is true). Where it is turned off (passwordAuth false) the route returns 403 PASSWORD_AUTH_DISABLED."
route("POST","/travelers","createTraveler","Session","TravelerCredentials",secure=False,desc="Create a traveler account with an email and password and open a traveler session. Staff accounts cannot be created here. A reused email returns EMAIL_UNAVAILABLE."+password_availability,errors=[invalid_details,password_disabled,email_unavailable,rate_limited,service_busy])
schemas["TravelerCredentials"]["properties"]["code"]={"type":"string","pattern":"^[0-9]{6}$"}
schemas["FactorChange"]=model(dict(action=enum("begin","confirm","disable"),password=string,code=string),["password","code"])
schemas["FactorState"]=model(dict(enabled=boolean,secret=string),["secret"])
route("GET","/account/authenticator","authenticatorStatus","FactorState",desc="Password account authenticator status.")
route("POST","/account/authenticator","changeAuthenticator","FactorState","FactorChange",desc="Begin with password, confirm with a six-digit code within ten minutes, disable with password and a fresh code.",errors=[invalid_details,password_throttled])
route("POST","/session/password","signInWithPassword","Session","TravelerCredentials",secure=False,desc="Open a traveler session with the email and password of a self-created account. When enabled, supply a fresh six-digit authenticator code. Ten consecutive failures lock sign-in for 15 minutes (TOO_MANY_ATTEMPTS)."+password_availability,errors=[password_disabled,password_throttled,service_busy])
schemas["SessionInfo"]=model(dict(alias=string,role=string,audience=ref("Audience")))
schemas["Account"]=model(dict(saved=boolean,name={"type":"string","maxLength":limits["accountName"]["max"]},email={"type":"string","maxLength":limits["accountEmail"]["max"]}),["name","email"])
route("GET","/account","account","Account")
route("PUT","/account","saveAccount","Account","Account",desc="Save (saved true, with name and email) or erase (saved false) the traveler's details. A missing or non-boolean saved returns CONSENT_REQUIRED; an unsupported field, an empty or unsafe name, a name over %d characters or an invalid email returns INVALID_DETAILS. Since v1.2.2 a name or email failure names error.field (name or email) so the client can mark that input; an unsupported field names none."%limits["accountName"]["max"],
      errors=[("400","Consent missing (CONSENT_REQUIRED) or details that do not meet the rules (INVALID_DETAILS).","Error",correlation_header)])
route("GET","/session","currentSession","SessionInfo")
route("DELETE","/session","signOut","Empty")
route("POST","/session/step-up","stepUp","Empty","Assertion",errors=[rate_limited])
page_size=bounded(integer,limits["pageSize"])
catalog_sorts=["recommended","price","price_desc","rating","duration"]
# The hotel destination (and its alias q) is free text with a published limit (limits.json hotelDestination, v1.2.3).
# v1.2.4 (PM decision 64): the API applies the limit and the hidden-character rule to the value as sent, without
# trimming (validation/schema.mjs optionalString and hasHiddenCharacters), so clients trim before sending. The hotel
# kind's parseSearch runs for GET /v1/hotels and for a hotel offer's GET /v1/offers/{id}, on destination and on q.
hotel_place=limits["hotelDestination"]["max"]
def hotel_rules(name):
    return ("at most %d UTF-16 code units (INVALID_QUERY 'Enter a destination of up to %d characters.', error.field %s). A control "
            "or format character (Unicode Cc or Cf, such as a line break, tab, zero-width or bidi character or soft hyphen) is refused "
            "first with INVALID_QUERY 'Remove hidden characters from the destination.' (error.field %s). Both rules apply to the value "
            "as sent: the API counts and checks it without trimming, so clients trim before sending and refuse both before sending, "
            "with the same sentences (v1.2.4).")%(hotel_place,hotel_place,name,name)
def hotel_text(name, what):
    return qp(name,{"type":"string","maxLength":hotel_place},desc=what+" Hotels: "+hotel_rules(name))
for k in ["hotels","flights"]:
    shared=params("q destination origin startDate endDate guests cabin stops")
    if k=="hotels":
        shared=[hotel_text("q","Alias of destination.") if p["name"]=="q" else hotel_text("destination","Free-text place to stay, matched against the property's city and country.") if p["name"]=="destination" else p for p in shared]
    shared+=[qp("refundable",enum("true","false"),desc="true keeps refundable rates only: offers whose cancellation tier at the request instant (details.cancellation.tier) is free or fee. A rate past its deadline (tier none) is left out. An offer whose tier cannot be computed is kept when it has the cancel capability.")]
    if k=="hotels": shared.append(qp("category"))
    shared+=[qp("sort",enum(*catalog_sorts)),qp("cursor"),qp("limit",page_size)]
    route("GET","/"+k,k,"OfferPage",params=shared,secure=False)
car_rental=[
    qp("pickup",location_code,True,"Pickup counter code."),
    qp("dropoff",location_code,desc="Drop-off counter code in the same country as pickup (INVALID_ROUTE otherwise). Defaults to pickup."),
    qp("pickupDate",local_date,True,"Pickup date in the pickup zone. The pickup instant must be in the future and the date at most %d days ahead."%limits["bookingHorizonDays"]["max"]),
    qp("pickupTime",local_time,True,"Pickup time in the pickup zone, within counter hours (OUTSIDE_COUNTER_HOURS otherwise)."),
    qp("dropoffDate",local_date,True,"Drop-off date in the drop-off zone."),
    qp("dropoffTime",local_time,True,"Drop-off time in the drop-off zone; after pickup and within %d started days (INVALID_DATES otherwise)."%limits["rentalDays"]["max"]),
    qp("driverAge",ref("DriverAgeBand"),desc="Driver age band; defaults to 25_69 (DRIVER_AGE_UNSUPPORTED otherwise)."),
]
route("GET","/cars","cars","OfferPage",secure=False,params=car_rental+[
    qp("vehicleClass",ref("VehicleClass")),qp("transmission",ref("Transmission")),qp("supplier",ref("RentalSupplier")),
    qp("seats",bounded(integer,limits["carSeats"]),desc="Minimum seats."),
    qp("refundable",enum("true","false"),desc="true keeps free-cancellation rates only: offers whose cancellation tier at the request instant (details.cancellation.tier) is free. Inside 24 hours of pick-up (tier late) and for prepaid rates (tier none) a rate is left out. An offer whose tier cannot be computed is kept when it has the cancel capability."),
    qp("sort",enum("recommended","price","price_desc")),qp("cursor"),qp("limit",page_size)],
    desc="Car rental offers for one pickup and drop-off. Every rental field marked required must be sent; a search never falls back to sample dates, so a search without dropoffDate or dropoffTime returns INVALID_DATES. Only where the drop-off is optional (GET /v1/offers/{id}) does a car with no drop-off date and no drop-off time drop off 72 hours after pick-up (3 rental days, across clock changes; its drop-off wall time can differ from the pick-up time). Totals include the young-driver and one-way fees and tax; the counter deposit is never included. Invalid values return INVALID_QUERY, INVALID_ROUTE, INVALID_DATES, OUTSIDE_COUNTER_HOURS or DRIVER_AGE_UNSUPPORTED.")
# Offer detail takes the same rental fields, all optional (absent ones browse sample values).
# v1.2.4: a hotel offer checks destination and q with the GET /v1/hotels rules (hotel_rules); the offer does not depend on them.
offer_params=params("origin")+[
    qp("destination",{"type":"string","maxLength":hotel_place},desc="Hotel offers: "+hotel_rules("destination")+" The hotel offer itself does not depend on it. Flight offers read it as the arrival airport code; car offers ignore it."),
    qp("q",{"type":"string","maxLength":hotel_place},desc="Alias of destination. Hotel offers: "+hotel_rules("q")+" Other kinds ignore it."),
]+params("startDate endDate guests cabin passengers")+[{k:v for k,v in row.items() if k!="required"} for row in car_rental]
route("GET","/offers/{id}","offer","Offer",params=offer_params,secure=False,desc="One offer priced for the query. Fields absent from the query take sample values for browsing: dates absent from the query browse a start 35 days after today in the property, origin-airport or pick-up zone (by the server clock; a car picks up at 10:00); a chosen start that has already passed in the offer's zone returns INVALID_DATES. A car with no drop-off date and no drop-off time drops off 72 hours after pick-up (3 rental days, across clock changes); with only a drop-off date it drops off at the pick-up time, and with only a drop-off time it drops off 3 calendar days after the pick-up date.")
schemas["RentalRate"]=model(dict(supplier=string,vehicle=string,category=string,transmission=string,seats=integer,
    currency=currency,totalMinor=minor,paymentType=enum("prepaid","postpaid","guarantee"),rateKey=string),["rateKey"])
schemas["RentalRates"]=model(dict(items={"type":"array","items":ref("RentalRate")},testLocation=boolean))
route("GET","/car-rates","carRates","RentalRates",secure=False,params=[
    qp("pickup",enum("YYZ","YVR","YYC","YUL","BZE","JFK","MIA","LHR","TEST"),True),
    qp("pickupDate",local_date,True),qp("dropoffDate",local_date,True),
    qp("age",{"type":"integer","minimum":21,"maximum":99},True),
    qp("residence",{"type":"string","pattern":"^[A-Z]{2}$"},True)],
    desc="Same-location, 10:00 local pickup and return. A rateKey permits a final quote for a pay-at-counter rate. TEST selects Duffel Test Drive in sandbox only.")
schemas["RentalQuoteRequest"]=model(dict(rateKey=string))
schemas["RentalDriver"]=model(dict(givenName=string,familyName=string,bornOn=local_date,email=string,phone=string))
schemas["ReserveRental"]=model(dict(quoteId=string,acceptedTotalMinor=minor,currency=currency,driver=ref("RentalDriver")))
schemas["RentalReservation"]=model(dict(id=string,status=string,vehicle=string,supplier=string,location=string,
    pickupDate=local_date,dropoffDate=local_date,age=integer,residence=string,totalMinor=minor,currency=currency,
    terms=strs,freeCancellation=boolean,expiresAt=string,confirmation=string,driverName=string,confirmedAt=string),
    ["confirmation","driverName","confirmedAt"])
schemas["RentalList"]=model(dict(items={"type":"array","items":ref("RentalReservation")}))
route("POST","/rental-quotes","rentalQuote","RentalReservation","RentalQuoteRequest",desc="Final pay-at-counter quote for this traveler.")
route("POST","/rentals","reserveRental","RentalReservation","ReserveRental",desc="Reserve once per quote with the exact accepted amount and driver. Pending requires lookup.")
route("GET","/rentals","rentals","RentalList",desc="This traveler's pay-at-counter reservations.")
route("POST","/rentals/{id}/cancel","cancelRental","RentalReservation","Empty",desc="Cancel a free-cancellation rental.")
route("GET","/capabilities","travelCapabilities","TravelCapabilities",secure=False,desc="Active internal test profile and supported products. Public, read-only. Unknown, mixed, live or incomplete settings are unavailable to internal clients. A test client may send X-DJL-Require-Profile: mock or sandbox on every request to require that exact pairing. Mismatch fails with NOT_SUPPORTED before dispatch, including on retries. This only narrows access and never replaces authentication or supplier validation.")
route("GET","/payment-config","paymentConfig","PaymentConfig",secure=False,desc="How checkout takes a payment in this deployment (v1.2.5): provider mock (the synthetic tok_mock_ choices, as before) or stripe with the publishableKey of the mode (pk_test_ in a sandbox, pk_live_ in live mode). Read it before showing the payment step; any other provider value means no payment can be taken by this client. Public and read-only; never carries a secret.")
route("POST","/quotes","quote","Quote","QuoteRequest",desc="Reprices the offer on the server and binds the total until expiresAt. v1.2.2: details.cancellation (CancellationStatus) is the cancellation tier in force now for the quoted offer, omitted when the supplier's terms cannot be read within 1.5 seconds. A free-cancellation deadline that has already passed is never sent.")
route("POST","/bookings","purchase","Trip","Purchase",params=[{"in":"header","name":"Idempotency-Key","required":True,"schema":string}],
      desc="Same owner and key replay the intent. Order of checks: unknown body fields are refused with 400 INVALID_REQUEST before the key lookup. Of the purchase checks, the quote id and the Idempotency-Key are checked first (a malformed quote id gets the uniform unavailable response, a missing or malformed key 400 INVALID_IDEMPOTENCY_KEY). Then, under the owner lock, a key that already has a booking replays that booking when the cleaned fields (quoteId, acceptedTotalMinor, passengerName, contactEmail and, since v1.2.6, contactPhone and travelers when sent) match, and returns 409 IDEMPOTENCY_CONFLICT when any field fails validation (paymentToken included) or differs; the payment token is not part of the request identity, so any valid token replays. A key without a booking keeps the 400 validation errors (INVALID_PAYMENT_TOKEN, INVALID_TRAVELER, INVALID_PRICE). Only then is the quote checked, in this order: a quote this traveler cannot read gets the uniform unavailable response, a passengerName the quote's kind refuses (a car needs the lead driver's name) 400 INVALID_TRAVELER, traveler details that do not match the quote's travelerRequirements (a missing entry or field, a date of birth outside its range, a missing contactEmail or contactPhone, or travelers sent for a quote without requirements) 400 INVALID_TRAVELER naming error.field (v1.2.6), an expired quote 409 QUOTE_EXPIRED, a car whose pickup has started 400 INVALID_DATES (field pickupDate), an accepted total that differs from the quote 409 PRICE_CHANGED and a quote that already belongs to a booking under another key 409 QUOTE_USED. Every purchase verifies the payment method with the payments provider before risk review, whatever the risk decision: a declined method returns 402 PAYMENT_DECLINED, one that needs verification 402 PAYMENT_STEP_UP_REQUIRED and a malformed or unknown token 400 INVALID_PAYMENT_TOKEN, so a purchase risk would hold or decline is refused the same way instead of being recorded as held or declined. Verification never holds funds and nothing is recorded when it refuses, so the same Idempotency-Key can retry with a new payment decision. A held booking keeps the verified method and is authorized only after release. A car whose pickup started between quote and purchase returns 400 INVALID_DATES with field pickupDate. A payments provider that cannot verify methods right now returns 503 PROVIDER_UNAVAILABLE (MOCK_PROVIDER_OUTAGE in synthetic drills, PROVIDER_MISCONFIGURED for a live payments adapter whose method check is not configured). The 202 response is the trip as recorded: status pending with paymentStatus authorized when checkout authorized the exact total, paymentStatus not_started when the authorization outcome is unknown (the booking is reconciled by the order worker before fulfilment) and supplierStatus not_started until fulfilment. Fulfilment runs a few seconds later; poll GET /v1/trips/{id} until status leaves pending. status confirmed or ticketed is only ever sent together with supplierStatus accepted and paymentStatus captured.",
      errors=[("400","Invalid purchase: INVALID_REQUEST (an unsupported body field, refused before the key lookup), INVALID_PAYMENT_TOKEN (malformed, or a token the payments provider does not recognise at verification), INVALID_DATES (field pickupDate for a car pickup that has started), INVALID_TRAVELER, INVALID_PRICE or INVALID_IDEMPOTENCY_KEY. Field errors are returned only when the Idempotency-Key has no booking; for a key that already bought they are 409 IDEMPOTENCY_CONFLICT.","Error",correlation_header),
              ("402","The payment method was refused at checkout verification or authorization (PAYMENT_DECLINED) or needs verification first (PAYMENT_STEP_UP_REQUIRED). Nothing is recorded; a new payment decision is required and may reuse the same Idempotency-Key. With provider stripe (v1.2.5) PAYMENT_STEP_UP_REQUIRED carries error.clientSecret: complete the 3-D Secure step with handleNextAction, then resubmit the same purchase (same Idempotency-Key, same paymentToken), which books the intent the step was completed on. Without clientSecret (mock) choose a payment again.","Error",correlation_header),
              ("409","The purchase conflicts with what is recorded; no booking is created by this request. IDEMPOTENCY_CONFLICT: the Idempotency-Key already has a booking and this request's cleaned fields differ from it or fail validation (check My Trips; never buy again under a new key on the same screen). QUOTE_USED: the quote already belongs to a booking (check My Trips). QUOTE_EXPIRED: the quote expired; request a fresh quote. PRICE_CHANGED: acceptedTotalMinor is not the quoted total; review and accept the new total.","Error",correlation_header),
              ("503","A provider is unavailable (PROVIDER_UNAVAILABLE, including a payments provider that cannot verify methods; MOCK_PROVIDER_OUTAGE in synthetic drills; PROVIDER_MISCONFIGURED when the live method check is not configured; RISK_UNAVAILABLE). Nothing is recorded. Retry only with the same Idempotency-Key.","Error",retry_header)])
route("GET","/trips","trips","TripPage",params=[qp("cursor"),qp("limit",page_size)],desc="Only current traveler trips.")
route("GET","/trips/{id}","trip","Trip")
route("GET","/trips/{id}/receipt","receipt","Trip")
route("POST","/trips/{id}/cancellation-quote","cancellationQuote","CancellationQuote","Empty")
route("POST","/trips/{id}/cancel","cancel","Trip","Cancel")
# Staff minimal response models. Actions are additionally checked against the PRD policy.
schemas.update({"StaffItem":model({"id":string,"title":string,"status":string,"version":integer,"fields":obj,"actions":strs}),"StaffPage":page("StaffItem"),"StaffCommand":model({"action":string,"version":integer,"reason":string,"amountMinor":integer,"currency":currency,"target":string,"role":string,"decision":string,"message":{"type":"string","maxLength":2000}},["reason","amountMinor","currency","target","role","decision","message"])})
schemas["StaffItem"]["properties"]["fields"]=described(obj,"Minimal record facts for the staff role. Case, risk and refund rows carry kind (a ProductKind value: label the row by product and show a generic label for an unknown kind). Car rows on cases, risk and refunds add pickup and dropoff (counter code, local date and 24-hour time and the counter's place-style zone, for example \"YYZ · Mon, Jan 11, 2027 · 10:00 (Toronto time)\"; v1.2.2, previously \"YYZ 2027-01-11 10:00 local\"), vehicleClass and supplier; never the driver's name, age band or contact. Support desk rows (v1.5) carry reference, topic, priority (normal or urgent), kind and booking (empty when the case names no booking), messageCount, lastAuthor, openedAt and updatedAt; the detail adds messages (author traveler, agent or system; body; time). Never the traveler's alias or contact.")
schemas["StaffWorkspace"]=model(dict(counts=obj))
route("GET","/staff","workspace","StaffWorkspace")
route("POST","/staff/access","inviteStaff","StaffItem","StaffCommand")
for group in ["cases","risk","refunds","access","audit","support"]:
    route("GET","/staff/"+group,"list"+group.title(),"StaffPage",params=params("q cursor limit"))
    route("GET","/staff/"+group+"/{id}","get"+group.title(),"StaffItem")
    if group!="audit": route("POST","/staff/"+group+"/{id}","act"+group.title(),"StaffItem","StaffCommand")
# Probes live outside /v1 and carry no session. Bodies hold status, build and component codes only.
schemas["Health"]=model(dict(status=enum("ok"),mode=enum("synthetic","production")))
schemas["Liveness"]=model(dict(status=enum("live"),build=string,checks={"type":"object","additionalProperties":string},uptimeSeconds=minor),["build"])
schemas["Readiness"]=model(dict(status=enum("ready","not_ready"),build=string,checks=described({"type":"object","additionalProperties":string},"Component codes: config, database, migrations (ok, ahead, pending or unknown), provider_<name> (blocking) and advisory_<name> (reported only).")),["build"])
probe_desc="Probe. Never routed through the audience gateways."
route("GET","/health","health","Health",secure=False,prefix="",desc=probe_desc+" The process is up and its schema is reachable (kept for existing callers).")
route("GET","/livez","liveness","Liveness",secure=False,prefix="",desc=probe_desc+" The process is running. No I/O.")
route("GET","/readyz","readiness","Readiness",secure=False,prefix="",desc=probe_desc+" Ready for traffic: configuration, database, migration head and blocking providers, each checked within 1.5 seconds.",
      errors=[("503","Not ready. The body names the failing component codes.","Readiness",correlation_header)])
schemas["Trip"]["properties"].update(status=ref("TripStatus"),supplierStatus=ref("SupplierStatus"),paymentStatus=ref("PaymentStatus"),riskStatus=ref("RiskStatus"))
schemas["Offer"]["properties"]["totalMinor"]=dict(money)
schemas["Offer"]["properties"]["propertyFeeMinor"]=dict(money)
schemas["Offer"]["properties"]["totalMinor"]["description"]="Amount due online in minor units. Separate property fees and car counter deposits are excluded from online authorization and capture."
schemas["Offer"]["properties"]["propertyFeeMinor"]["description"]="Additional amount due at the property in minor units."
schemas["Offer"]["properties"]["refundable"]=described(boolean,"Sent on car offers: true when the rate has free cancellation. Every kind also signals this with the cancel capability.")
schemas["Offer"]["properties"]["details"]={**obj,"description":"For hotels stayTotalMinor includes the online amount and separate property fee. Hotel fields include local checkIn/checkOut dates, nights, room and IANA timeZone. Flight segments pair departureLocal and arrivalLocal wall times with departureTimeZone and arrivalTimeZone, dayOffset, stops and elapsed durationMinutes. Present each airport in its own zone. Car details follow CarDetails: each counter in its own zone, the deposit held at the counter and never charged online. v1.2.2: every kind's offer responses carry cancellation (CancellationStatus), the tier in force at the request instant; a cancellation deadline that has passed is omitted.","x-kind-schemas":{"car":"#/components/schemas/CarDetails"},"x-detail-schemas":{"cancellation":"#/components/schemas/CancellationStatus"}}
schemas["Trip"]["properties"]["paymentStatus"]=described(string,"PaymentStatus value. authorized from the purchase response on when checkout authorized the exact total; not_started while an unknown authorization outcome awaits reconciliation and for held or declined purchases; captured once the trip is confirmed or ticketed.")
schemas["Trip"]["properties"]["supplierStatus"]=described(string,"SupplierStatus value. not_started until the order worker fulfils a pending trip (a few seconds after purchase); accepted whenever status is confirmed or ticketed.")
schemas["Trip"]["properties"]["details"]={**described(obj,"The booked offer's details plus capabilities, passengerName (owner only), refundStatus and cancellation (CancellationStatus, the tier in force now; omitted when supplier terms are unavailable). Car trips follow CarDetails with those additions."),"x-detail-schemas":{"cancellation":"#/components/schemas/CancellationStatus"}}
schemas["Quote"]["properties"]["expiresAt"]={"type":"string","format":"date-time","description":"Absolute UTC expiry. A purchase at or beyond the deadline requires a fresh quote. v1.2.2: never later than details.cancellation.deadlineAt (or the offer's cancellationDeadlineAt), so a quote cannot be bought after the cancellation tier it shows has ended; a fresh quote then shows the tier in force."}
# Error codes clients may branch on. status lists every HTTP status the code is sent with.
error_codes={
    "INVALID_REQUEST":(400,"The body is malformed or has an unsupported field."),
    "REQUEST_TOO_LARGE":(413,"The body is too large."),
    "INVALID_QUERY":(400,"A search or filter value is malformed or unsupported. A hotel destination (GET /v1/hotels, and a hotel offer on GET /v1/offers/{id}) over %d characters as sent or with hidden characters names error.field destination (or q)."%limits["hotelDestination"]["max"]),
    "INVALID_PAGE":(400,"Page size outside 1-50."),
    "INVALID_DATES":(400,"Missing, malformed, past or out-of-range dates or times (a start more than %d days ahead included), a car pickup instant that has passed, at quote or at purchase, and a local time skipped by a clock change. error.field names the date input."%limits["bookingHorizonDays"]["max"]),
    "INVALID_QUANTITY":(400,"Traveler count outside 1-9, or not 1 for a car."),
    "INVALID_ROUTE":(400,"Unsupported or identical airports, a missing or unknown rental counter, or a car drop-off in another country."),
    "OUTSIDE_COUNTER_HOURS":(400,"Car pickup outside counter hours (07:00-23:00 local)."),
    "DRIVER_AGE_UNSUPPORTED":(400,"Driver age band not offered (under 21 or unknown)."),
    "UNSUPPORTED_KIND":(400,"The product kind is not supported. Never treat it as another kind."),
    "CABIN_UNAVAILABLE":(409,"The flight is not sold in the requested cabin."),
    "NOT_FOUND":(404,"Uniform response for missing and inaccessible records."),
    "UNAVAILABLE":([404,409,503],"Uniform staff or identity unavailability."),
    "METHOD_UNAVAILABLE":(405,"The method is not served on this path."),
    "ORIGIN_UNAVAILABLE":(403,"The request host or origin is not accepted."),
    "SIGN_IN_REQUIRED":(401,"Sign in first."),
    "SESSION_UNAVAILABLE":(401,"The session or credentials were not accepted."),
    "STEP_UP_REQUIRED":(403,"Verify the staff passkey again before this action."),
    "PASSKEY_UNAVAILABLE":(401,"The passkey was not accepted."),
    "IDENTITY_UNAVAILABLE":(503,"Passkey verification is temporarily unavailable."),
    "INVALID_COMMAND":(400,"The command is malformed."),
    "INVALID_FIXTURE":(400,"The synthetic sign-in request is malformed."),
    "INVALID_DETAILS":(400,"Account details or credentials do not meet the rules."),
    "CONSENT_REQUIRED":(400,"Explicit consent is required to save account details."),
    "EMAIL_UNAVAILABLE":(409,"The email cannot be used for a new account."),
    "PASSWORD_AUTH_DISABLED":(403,"Email and password sign-in is turned off in this environment."),
    "TOO_MANY_ATTEMPTS":(429,"Password sign-in is locked for 15 minutes after ten failures. Retry-After is the seconds left on the lock (at most 900)."),
    "RATE_LIMITED":([429,503],"429: too many identity requests from one source (Retry-After default 60). 503: an upstream provider is throttling. Honour Retry-After when sent."),
    "SERVICE_BUSY":(503,"Password checks are saturated. Honour Retry-After (default 1) and retry the same request."),
    "INVALID_TRAVELER":(400,"Passenger or lead driver name, contact email or phone, or a traveler detail the quote's supplier requires (Purchase.travelers, v1.2.6) is missing or does not meet the rules. error.field names the input: passengerName, contactEmail, contactPhone or travelers[<index>].<field>."),
    "INVALID_PRICE":(400,"acceptedTotalMinor is missing or not a positive integer."),
    "INVALID_PAYMENT_TOKEN":(400,"The payment token is not an accepted token for this deployment's payments provider (GET /v1/payment-config): a mock token in stripe mode, a Stripe reference in mock mode, or a malformed or unknown token."),
    "INVALID_IDEMPOTENCY_KEY":(400,"The Idempotency-Key header is missing or malformed."),
    "IDEMPOTENCY_CONFLICT":(409,"The Idempotency-Key already has a booking and this request differs from it or fails validation. Check My Trips; never buy again under a new key on the same screen."),
    "QUOTE_EXPIRED":(409,"The quote or cancellation quote expired. Request a fresh one."),
    "QUOTE_USED":(409,"The quote already belongs to a booking. Check My Trips."),
    "PRICE_CHANGED":(409,"The total changed. Review and accept the new total."),
    "SOLD_OUT":(409,"The room, fare or vehicle class sold out. Choose another offer."),
    "RETURN_UNAVAILABLE":(409,"The return leg is unavailable."),
    "PAYMENT_DECLINED":(402,"Payment was declined. Checked on every purchase before risk review. A new payment decision is required."),
    "PAYMENT_STEP_UP_REQUIRED":(402,"Payment verification is required before retrying. Checked on every purchase before risk review. With provider stripe, error.clientSecret is sent: complete the step with handleNextAction and resubmit the same purchase under the same Idempotency-Key."),
    "RISK_UNAVAILABLE":(503,"Review is temporarily unavailable."),
    "SUPPLIER_UNAVAILABLE":(409,"The supplier cannot fulfil the booking."),
    "NOT_CANCELLABLE":(409,"The booking is nonrefundable."),
    "TRIP_NOT_SERVICEABLE":(409,"The trip cannot be changed in its current state."),
    "CANCELLATION_DEADLINE":(409,"The cancellation window has closed (past the last deadline; the trip's details.cancellation.tier is then none)."),
    "STALE_REQUEST":(409,"The record changed. Refresh it before deciding again."),
    "STALE_VERSION":(409,"The staff record version changed. Refresh before acting."),
    "AUTHORIZATION_EXPIRED":(409,"The payment authorization expired."),
    "INVALID_REFUND":([400,409],"The refund amount or state is not valid."),
    "REFUND_LIMIT":(409,"The refund exceeds the refundable balance."),
    "REFUND_BINDING_CHANGED":(409,"The refund's approved amount, currency, version or beneficiary changed. Fresh approval is required."),
    "REFUND_APPROVAL_REQUIRED":(403,"The refund needs a separate approver."),
    "PROVIDER_UNAVAILABLE":(503,"A provider is temporarily unavailable."),
    "MOCK_PROVIDER_OUTAGE":(503,"Synthetic environments only: a simulated provider outage. Treat it as PROVIDER_UNAVAILABLE."),
    "PROVIDER_MISCONFIGURED":(503,"The provider is not configured in this environment."),
    "OUTCOME_UNKNOWN":(503,"A provider result is pending confirmation. Retry only with the same intent, then check My Trips."),
    "SUPPLIER_OUTCOME_UNKNOWN":(503,"The supplier result is pending confirmation. Check My Trips before trying again."),
    "SUPPLIER_REJECTED":(409,"A provider refused the request."),
    "PAYMENT_ACTION_REQUIRED":(402,"The payment provider needs another verification step."),
    "REFUND_REJECTED":(409,"The provider cannot issue the refund as requested."),
    "INVALID_INPUT":(400,"A provider refused the request as invalid."),
    "NOT_SUPPORTED":(409,"The action is not supported for this product or provider."),
    "ACCESS_DENIED":(403,"The staff role or scope does not allow this record."),
    "ACTION_DENIED":(403,"The staff role does not allow this action."),
    "APPROVAL_DENIED":(403,"The approver may not approve this request."),
    "BINDING_CHANGED":(409,"The approved object changed. Fresh approval is required."),
    "GRANT_DENIED":(403,"The access grant is not allowed."),
    "GRANT_CONFLICT":(403,"The grant conflicts with an existing grant."),
    "LAST_ADMIN":(403,"The last administrator cannot be removed."),
    "CONTACT_UNAVAILABLE":(409,"Traveler contact is not available for this record."),
    "DECISION_REQUIRED":(400,"Choose a decision."),
    "PURPOSE_REQUIRED":(400,"State the purpose of the lookup."),
    "INVALID_NOTE":(400,"The note does not meet the rules."),
    "INVALID_ALIAS":(400,"The staff alias does not meet the rules."),
    "INVALID_DECISION":(400,"The decision is not supported."),
    "LOOKUP_LIMIT":(429,"Too many sensitive lookups. Try later."),
    "CASE_CLOSED":(409,"The support case is closed. Open a new case to continue."),
    "REQUEST_FAILED":(500,"Unexpected failure with no detail. Retry only with the same intent."),
}
schemas["Error"]["properties"]["error"]["description"]="Branch on code. PRICE_CHANGED, QUOTE_EXPIRED, SOLD_OUT and STALE_REQUEST require a refreshed offer or record. PAYMENT_DECLINED and PAYMENT_STEP_UP_REQUIRED require an explicit new payment decision. IDEMPOTENCY_CONFLICT rejects key reuse with a different purchase. RATE_LIMITED, TOO_MANY_ATTEMPTS and SERVICE_BUSY carry Retry-After, as do provider 429 and 503 responses that bring a hint. 4xx validation errors carry field when the server names the request field. Unauthorized objects receive a uniform unavailable response. x-error-codes lists every code a client may branch on; any other code is sent only with a 5xx status and means the service is unavailable."
schemas["Error"]["properties"]["error"]["x-error-codes"]={code:{"status":status,"description":text} for code,(status,text) in sorted(error_codes.items())}
for p,operations in paths.items():
    if p.startswith("/v1/staff/"):
        for op in operations.values(): op["description"]="Staff audience and explicit action permission required. Responses scope rows before pagination. Staff actions revalidate current grant, scope and object version at execution."
    elif p.startswith("/v1/trips"):
        for verb,op in operations.items():
            op["description"]="Owner-scoped itinerary. Foreign and missing trip IDs are unavailable. Use the returned cursor for the next page. Cancellation requires exact unexpired server terms."
            if op["operationId"] in ("trip","receipt","cancel"): op["description"]+=" The trip's details.cancellation (CancellationStatus) carries the cancellation tier in force now, omitted when supplier terms are unavailable."
            if op["operationId"]=="cancellationQuote": op["description"]+=" The quote names its tier (free, fee or late), deadlineAt and, for refundable car rates, lateFeeMinor; feeMinor is capped at the remaining refundable balance. Past the last deadline the request returns CANCELLATION_DEADLINE."
from platform_contract import publish
publish(schemas,model,ref,route,qp)
import support_contract
support_contract.publish(schemas,model,ref,route,enum)
components={
    "schemas":schemas,
    "parameters":{"CorrelationId":{"in":"header","name":"X-Correlation-ID","required":False,"schema":{"type":"string","pattern":"^[A-Za-z0-9][A-Za-z0-9._-]{7,63}$"},"description":"Optional request correlation id from a gateway. A value outside the pattern is replaced by a server-generated id."}},
    "headers":{
        "CorrelationId":{"description":"The correlation id used for this request: the accepted inbound value or a server-generated one. Quote it when reporting a problem.","schema":{"type":"string"}},
        "RetryAfter":{"description":"Whole seconds to wait before retrying, sent only on 429 and 503. RATE_LIMITED defaults to 60, SERVICE_BUSY to 1 and TOO_MANY_ATTEMPTS is the time left on the lock (at most 900); provider 503s carry it when the provider gave a hint.","schema":{"type":"integer","minimum":1,"maximum":86400}},
    },
    "securitySchemes":{"guest":{"type":"apiKey","in":"header","name":"X-DJL-Guest"},"session":{"type":"http","scheme":"bearer"}},
}
info={"title":"DJL Hotel and Flight local mock","version":"1.5.0",
      "description":"v1.5.0 adds the staff support inbox: GET /v1/staff/support, GET /v1/staff/support/{id} (with the message thread) and POST /v1/staff/support/{id} (actions reply_support_case with StaffCommand.message, and resolve_support_case) for support and manager roles in the traveler's org and team. v1.4.0 adds the traveler support desk: GET/POST /v1/support/cases, GET /v1/support/cases/{id}, POST /v1/support/cases/{id}/messages and /close, and POST /v1/support/assistant. v1.3.1 adds GET /v1/capabilities and an optional X-DJL-Require-Profile header for internal clients. v1.3.0 adds discovery, favorites, history and notifications. v1.2.8 adds pay-at-counter reservations. v1.2.7 adds read-only car rates. v1.2.6 adds (additive, no new required fields): Quote.travelerRequirements (TravelerRequirements: what the quote's supplier needs to book, omitted when nothing beyond today's fields is needed), Purchase.travelers (PurchaseTraveler: title, givenName, familyName, gender, bornOn) and Purchase.contactPhone, sent only when the quote asks for them, and Trip.supplierReferences (SupplierReferences: the supplier's confirmation code and its e-ticket or voucher documents, owner views only). v1.2.5 adds (additive, no new required fields): GET /v1/payment-config (PaymentConfig: provider mock, stripe with the mode's publishableKey, or unavailable), Error.error.clientSecret on 402 PAYMENT_STEP_UP_REQUIRED when the provider is stripe (complete the step with handleNextAction and resubmit the same purchase under the same Idempotency-Key), and Purchase.paymentToken accepted per provider (tok_mock_ in mock mode; ctoken_ or pm_ in stripe mode; anything else INVALID_PAYMENT_TOKEN). v1.2.4 documents (wording only; no new fields, API behaviour unchanged): the hotel destination limit and the hidden-character refusal apply to the value as sent, which the API counts and checks without trimming, so clients trim before sending (v1.2.3 said after trimming); GET /v1/offers/{id} publishes the same rules for hotel offers (maxLength %d on destination and q). v1.2.3 publishes (additive, no new fields): the hotel destination limit, %d UTF-16 code units (limits.json hotelDestination, maxLength on GET /v1/hotels destination and q), and the hidden-character refusal (INVALID_QUERY 'Remove hidden characters from the destination.', checked before the length). v1.2.2 adds (additive, no new required fields): CancellationStatus as Offer.details.cancellation on search results and offer detail and as Quote.details.cancellation, computed by the server for the request instant with the same rule as Trip.details.cancellation (inside 24 hours of a car pick-up a refundable rate is tier late); a passed cancellation deadline (cancellationDeadline, cancellationTimeZone, cancellationDeadlineAt) is omitted from offers and quotes; traveler-facing terms name the currency (USD 15.00, never $15.00) and say pick-up; staff car rows show pick-up and drop-off as '<counter> · <weekday, month day, year> · <HH:MM> (<place> time)'; PUT /v1/account INVALID_DETAILS names error.field name or email; POST /v1/session refuses a traveler alias that has a password (SESSION_UNAVAILABLE). v1.2.1 documents (additive, no new required fields): CancellationQuote.expiresAt as an RFC 3339 date-time; car counter amounts (depositMinor, extraKmMinor) in depositCurrency while young-driver and one-way fees are charged online in totalMinor; the POST /v1/bookings payment-method verification responses and the paymentStatus/supplierStatus a trip reports right after purchase; StaffItem.fields.kind on case and refund rows; details.cancellation omitted when supplier terms do not arrive within 1.5 seconds. v1.2 adds cancellation tiers (CancellationTier; CancellationQuote tier, deadlineAt and lateFeeMinor; CancellationStatus as Trip.details.cancellation), GET /v1/trips/{id}/receipt, Error.error.field on 4xx validation errors, the Retry-After values, the %d-day booking horizon and the purchase, account and password-route error responses. v1.1 added car rentals (GET /v1/cars, kind car, CarDetails, car quote fields), required QuoteRequest.startDate and documented rate-limit and busy responses, error codes and the /livez and /readyz probes. Changes within v1 are additive for readers: clients must tolerate unknown enum values and new optional fields."%(limits["hotelDestination"]["max"],limits["hotelDestination"]["max"],limits["bookingHorizonDays"]["max"])}
spec={"openapi":"3.1.0","info":info,"servers":[{"url":"http://127.0.0.1:4300"}],"paths":paths,"components":components}
text=json.dumps(spec,indent=2)+"\n"
if "--check" in sys.argv:
    if (root/"openapi.json").read_text()!=text: sys.exit("Contract drift in openapi.json: run build-contract.py")
else:
    (root/"openapi.json").write_text(text)
