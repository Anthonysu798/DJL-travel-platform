"""Smoke-test the isolated local preview with a fresh, disposable guest."""
import http.cookiejar
import json
from urllib.request import Request, build_opener, HTTPCookieProcessor, HTTPRedirectHandler

class LocalOnly(HTTPRedirectHandler):
    def redirect_request(self,*args):
        raise RuntimeError("Unexpected redirect from preview")

web='http://127.0.0.1:3018'
api='http://127.0.0.1:4318'
browser=build_opener(LocalOnly(),HTTPCookieProcessor(http.cookiejar.CookieJar()))
native=build_opener(LocalOnly())

def request(path,method='GET',direct=False):
    origin=api if direct else web
    opener=native if direct else browser
    req=Request(origin+path,method=method,data=b'{}' if method in ('POST','PUT') else None,
                headers={'Content-Type':'application/json','Origin':origin})
    with opener.open(req,timeout=60) as result:
        body=result.read()
        mime=result.headers.get_content_type()
        if mime=='application/json':
            return json.loads(body)
        if mime=='image/webp':
            assert body[8:12]==b'WEBP'
        else:
            assert mime=='text/html'
        return body

feed=request('/backend/v1/discovery/home')
assert request('/api/v1/travel/discovery/home',direct=True)['revision']==feed['revision']
assert b'Popular destinations' in request('/')
assert b'Saved destinations' in request('/saved')
place=feed['destinations'][0]
key=place['image']['url'].split('/')[-1].removesuffix('.webp')
assert request('/media/'+key)==request('/v1/media/'+key,direct=True)
assert set(request('/backend/v1/guest-sessions','POST'))=={'expiresAt'}
base='/backend/v1/favorites'
path=base+'/travel/destination/'+place['id']
assert request(base)['items']==[]
try:
    for _ in range(2):
        assert len(request(path,'PUT')['items'])==1
    assert request(base)['items'][0]['id']==place['id']
    inbox='/backend/v1/notifications'
    page=request(inbox)
    assert page['unreadCount']==1 and page['items'][0]['target']=='saved'
    assert request(inbox+'/read-all','POST')['unreadCount']==0
finally:
    assert request(path,'DELETE')['items']==[]
assert request(inbox)['items']==[]
print('PASS shared revision, web pages, WebP parity, guest cookie, favorites and inbox')
