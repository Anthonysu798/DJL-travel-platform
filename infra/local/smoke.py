"""Drive a fresh integrated booking and refund through the local HTTP boundary. Safe output only.

Targets http://127.0.0.1:$DJL_LOCAL_API_PORT (default 4300), so it can run against a temporary API."""
import argparse, json, os, runpy, subprocess, time, uuid
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import Request, build_opener, HTTPRedirectHandler, ProxyHandler

class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None

opener=build_opener(ProxyHandler({}), NoRedirect())
def api(method,path,token=None,body=None,expected=200,headers=None):
    port=int(os.getenv('DJL_LOCAL_API_PORT',4300))
    req=Request(f'http://127.0.0.1:{port}/v1/'+path,method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={**({'Authorization':'Bearer '+token} if token else {}),'Content-Type':'application/json',**(headers or {}),
                 'X-DJL-Require-Profile':'mock'})
    try: res=opener.open(req,timeout=8)
    except HTTPError as e: res=e
    result=json.load(res)
    if res.status!=expected: raise RuntimeError(f"{method} {path.split('/')[0]} expected {expected}, observed {res.status} {result.get('error',{}).get('code','')}")
    return result
def probes():
    # Liveness, readiness and correlation-id echo. Only status codes and component codes are printed.
    port=int(os.getenv('DJL_LOCAL_API_PORT',4300))
    cid='smoke-'+uuid.uuid4().hex[:16]
    for path in ('livez','readyz'):
        req=Request(f'http://127.0.0.1:{port}/'+path,headers={'X-Correlation-ID':cid})
        try: res=opener.open(req,timeout=8)
        except HTTPError as e: res=e
        body=json.load(res)
        if res.status!=200: raise RuntimeError(f"GET /{path} expected 200, observed {res.status} {sorted(k for k,v in body.get('checks',{}).items() if v not in ('ok','unknown') and not k.startswith('advisory_'))}")
        if res.headers.get('X-Correlation-ID')!=cid: raise RuntimeError(f'GET /{path} did not echo the forwarded correlation id')
    print('PASS liveness, readiness and correlation-id echo')
def quote_body(offer_id):
    # POST /v1/quotes requires travel dates (and an end date for stays); use the offer's own sample dates.
    details=api('GET','offers/'+offer_id)['details']
    body={'offerId':offer_id,'startDate':details['startDate']}
    if details.get('endDate'): body['endDate']=details['endDate']
    return body
def login(alias):
    return api('POST','session',body={'alias':alias,'audience':'traveler'})['token']
def fresh_staff_sessions():
    local=Path(__file__).resolve().parent
    env=runpy.run_path(local/'stack.py')['env']()
    result=subprocess.run(['node',local.parents[1]/'tests/security/fresh-smoke-auth.mjs'],
        env=env,check=True,capture_output=True)
    return json.loads(result.stdout)
def wait_trip(token,key,matches):
    for i in range(55):
        trip=api('GET','trips/'+key,token)
        if matches(trip): return trip
        time.sleep(.35)
    raise RuntimeError('Timed out waiting for expected booking transition: '+trip['status'])
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--fresh-staff-fixtures',action='store_true',help='Enroll temporary test passkeys in a fresh disposable mock stack.')
    args=parser.parse_args()
    if api('GET','capabilities').get('profile')!='mock' or api('GET','payment-config')!={'provider':'mock'}:
        raise SystemExit('A mock-only booking stack is required.')
    probes()
    staff=fresh_staff_sessions() if args.fresh_staff_fixtures else {}
    traveler=login('traveler_A');other=login('traveler_B')
    api('POST','session',body={'alias':'support','audience':'staff'},expected=401)
    api('GET','staff/cases',traveler,expected=401)
    q=api('POST','quotes',traveler,quote_body('hotel-refund'),201)
    key=str(uuid.uuid4());body={'quoteId':q['id'],'paymentToken':'tok_mock_success','acceptedTotalMinor':q['totalMinor']}
    trip=api('POST','bookings',traveler,body,202,{'Idempotency-Key':key});tid=trip['id']
    assert api('POST','bookings',traveler,body,202,{'Idempotency-Key':key})['id']==tid
    wait_trip(traveler,tid,lambda t:t['status']=='confirmed')
    api('GET','trips/'+tid,other,expected=404)
    print('PASS hotel purchase, duplicate replay, confirmation and foreign-owner denial')
    prior=0
    if staff:
        support,finance=staff['support'],staff['finance']
        case=api('GET','staff/cases/'+tid,support)
        api('POST','staff/cases/'+tid,support,{'action':'request_refund','version':case['version'],'reason':'service_adjustment','amountMinor':1100,'currency':q['currency']})
        req=next(i for i in api('GET','staff/refunds',finance)['items'] if i['fields']['bookingId']==tid)
        api('GET','staff/refunds/'+req['id'],support,expected=404)
        appr={'action':'approve_or_reject','decision':'approve','version':req['version']}
        api('POST','staff/refunds/'+req['id'],finance,appr)
        wait_trip(traveler,tid,lambda t:t['refundedMinor']==1100)
        prior=1100
        print('PASS maker/checker partial refund, requester denial and owner-visible settlement')
    cancel=api('POST','trips/'+tid+'/cancellation-quote',traveler,{},201)
    assert cancel['refundMinor']+cancel['feeMinor']+prior==trip['totalMinor'], 'Cancellation fee and prior refund must reconcile'
    api('POST','trips/'+tid+'/cancel',traveler,{'quoteId':cancel['id']},202)
    wait_trip(traveler,tid,lambda t:t['status']=='cancelled' and t['refundedMinor']==prior+cancel['refundMinor'])
    print('PASS exact cancellation quote and settlement')
    q=api('POST','quotes',traveler,quote_body('flight-risk'),201)
    hold=api('POST','bookings',traveler,{'quoteId':q['id'],'paymentToken':'tok_mock_success','acceptedTotalMinor':q['totalMinor']},202,{'Idempotency-Key':str(uuid.uuid4())})
    assert hold['status']=='held'
    if staff:
        manager,analyst=staff['manager'],staff['risk_analyst']
        rid=hold['id'];api('GET','staff/risk/'+rid,manager,expected=404)
        case=api('GET','staff/risk/'+rid,analyst)
        api('POST','staff/risk/'+rid,analyst,{'action':'hold_release_or_decline','version':case['version'],'reason':'reviewed','decision':'release'})
        wait_trip(traveler,rid,lambda t:t['status']=='ticketed')
        print('PASS risk hold, manager denial, assigned analyst release and ticketing')
    else:
        print('PASS traveler-visible hold and staff audience denial')
    for token in [traveler,other,*staff.values()]: api('DELETE','session',token)
if __name__=='__main__': main()
