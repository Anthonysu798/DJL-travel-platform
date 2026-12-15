"""Capture missing traveler routes using the emulator's real accessibility nodes."""
import argparse,os,re,subprocess,time,xml.etree.ElementTree as ET
from pathlib import Path
root=Path(__file__).resolve().parents[2];parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('serial');args=parser.parse_args()
assert re.fullmatch(r'emulator-\d+',args.serial)
adb=[str(Path(os.getenv('ANDROID_HOME',Path.home()/'Library/Android/sdk'))/'platform-tools/adb'),'-s',args.serial]
output=root/'docs/qa/screenshots/android/route-inventory';output.mkdir(parents=True,exist_ok=True)
def shell(*a):return subprocess.check_output(adb+['shell',*a],timeout=16,stderr=subprocess.DEVNULL)
width,height=map(int,re.findall(r'(\d+)x(\d+)',shell('wm','size').decode())[-1])
def label(n):return n.get('content-desc') or n.get('text') or ''
def nodes():
    for i in range(3):
        try:
            out=shell('uiautomator','dump','--compressed','/sdcard/djl-inventory.xml')
            if b'dumped' in out:
                result=[n for n in ET.fromstring(shell('cat','/sdcard/djl-inventory.xml')).iter('node') if n.get('package')=='com.djltravel.djl_travel']
                if result:return result
        except (ET.ParseError,subprocess.SubprocessError):pass
        time.sleep(.4)
    raise RuntimeError('The synthetic Flutter activity has no readable native tree.')
def tap(n):
    x,y,X,Y=map(int,re.findall(r'\d+',n.get('bounds')));assert X>x and Y>y
    shell('input','tap',str((x+X)//2),str((y+Y)//2));time.sleep(.45)
def find(pattern,scroll=False):
    for _ in range(8 if scroll else 2):
        ns=nodes()
        pick=next((n for n in ns if n.get('clickable')=='true' and re.search(pattern,label(n),re.I|re.S)),None)
        if pick is not None:return pick
        if scroll:shell('input','swipe',str(width//2),str(height*3//4),str(width//2),str(height//3),'420')
        time.sleep(.3)
    raise RuntimeError('Visible control unavailable: '+pattern)
def click(pattern,scroll=False):tap(find(pattern,scroll))
def capture(name):
    ns=nodes();png=subprocess.check_output(adb+['exec-out','screencap','-p'])
    cmd=['magick','png:-','-fill','#36382f']
    for n in ns:
        if n.get('class','').endswith('EditText') or re.search(r'[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}|@|^Traveler\n',label(n),re.I):
            x,y,X,Y=re.findall(r'\d+',n.get('bounds'));cmd+=['-draw',f'rectangle {x},{y} {X},{Y}']
    subprocess.run(cmd+['-resize','650x',str(output/(name+'.png'))],input=png,check=True)
    print('Captured',name,flush=True)
def mainTabs():
    for _ in range(5):
        ns=nodes()
        if any('Tab 3 of 4' in label(n) for n in ns):return
        back=next((n for n in ns if label(n)=='Back' and n.get('clickable')=='true'),None)
        if back is None:raise RuntimeError('No native back control')
        tap(back)
    raise RuntimeError('No main tab bar')
if __name__=='__main__':
    if any(label(n)=='Trip receipt' for n in nodes()):
        click('^Booking help$',True);capture('booking-help')
    mainTabs();click(r'^My Trips.*Tab');capture('trips')
    click(r'^Account.*Tab');capture('account');click('^Sign out$');capture('sign-in');click('^Sign in as Traveler A$')
    click(r'^Hotels.*Tab');capture('hotel-search');click('^Search hotels$');click(r'^Grand Resort.*',True);capture('hotel-details');click('Review final quote',True)
    find(r'^Pay USD',True);capture('checkout');mainTabs()
    click(r'^Flights.*Tab');capture('flight-search');click('^Search flights$');click('^Air Meridian.*',True);capture('flight-details');mainTabs()
    click(r'^My Trips.*Tab');click('^Air Meridian.*(?:issued|ticketed)',True);click('^Review cancellation$',True)
    find('^Confirm cancellation$',True);capture('cancellation-preview')
    print('PASS real Android primary route captures; no additional purchase or cancellation was confirmed.')
