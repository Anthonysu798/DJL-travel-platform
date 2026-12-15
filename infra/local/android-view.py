"""Display and operate the real synthetic Flutter emulator through a loopback browser tab."""
import argparse,json,os,re,struct,subprocess,threading
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('serial',help='Android emulator serial, e.g. emulator-5580')
parser.add_argument('--port',type=int,default=4317)
parser.add_argument('--app', choices=['development', 'standalone', 'shop'], default='development',
                    help='Allow interaction only with this specific Flutter runner.')
args=parser.parse_args()
if not re.fullmatch('emulator-[0-9]+',args.serial): parser.error('An emulator serial is required')
adb=Path(os.getenv('ANDROID_HOME',Path.home()/'Library/Android/sdk'))/'platform-tools/adb'
origin=f'http://127.0.0.1:{args.port}'
app='com.djltravel.djl_travel' if args.app=='development' else 'com.djltravel.qa.'+args.app
size=(0,0);lock=threading.Lock()
def device(*cmd,timeout=7):
    return subprocess.check_output([adb,'-s',args.serial,*cmd],timeout=timeout,stderr=subprocess.DEVNULL)
def target():
    # Avoid sending input to or recording another app after task switching.
    state=device('shell','dumpsys','activity','activities').decode()
    return any(' '+app+'/' in line for line in state.splitlines() if 'mResumedActivity' in line or 'topResumedActivity' in line)
html="""<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>DJL native Android emulator</title>
<style>*{box-sizing:border-box}body{background:#232422;color:#fafafa;font:14px system-ui;display:grid;place-content:start center;margin:0}main{display:flex;align-items:flex-start;gap:16px;padding:8px}img{display:block;height:min(91vh,900px);max-width:85vw;object-fit:contain;touch-action:none;cursor:pointer}aside{display:grid;gap:8px;width:130px}button,input{min-height:36px;width:100%}p{line-height:1.5}</style>
<main><img id="screen" alt="Live native Android screen" draggable="false"><aside><b>Native Android</b><span>DJL Travel emulator</span><button id="refresh">Refresh screen</button><button id="back">Back</button><button id="tab">Focus next</button><button id="enter">Select</button><input aria-label="Synthetic text" id="text" placeholder="Synthetic text"><button id="type">Type on device</button><p id="state" role="status"></p></aside></main>
<script>
const image=document.querySelector('img'),state=document.querySelector('#state');
let busy=false,held=null,objectURL=null;
async function render(){
 if(busy||held)return;
 busy=true;
 try{const r=await fetch('/frame',{cache:'no-store'});if(!r.ok)throw Error();const url=URL.createObjectURL(await r.blob());image.src=url;if(objectURL)URL.revokeObjectURL(objectURL);objectURL=url;state.textContent='';}
 catch{image.removeAttribute('src');state.textContent='Open DJL Travel on the emulator.'}finally{busy=false}
}
async function input(data){const r=await fetch('/input',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(data)});if(!r.ok)state.textContent='Native input unavailable.';setTimeout(render,170)}
function point(e){const b=image.getBoundingClientRect();return [Math.min(image.naturalWidth-1,Math.max(0,Math.floor((e.clientX-b.left)*image.naturalWidth/b.width))),Math.min(image.naturalHeight-1,Math.max(0,Math.floor((e.clientY-b.top)*image.naturalHeight/b.height)))]}
image.onpointerdown=e=>{held=point(e);image.setPointerCapture(e.pointerId)};
image.onpointerup=e=>{if(!held)return;const a=held,b=point(e);held=null;input(Math.hypot(a[0]-b[0],a[1]-b[1])>20?{op:'swipe',points:[...a,...b]}:{op:'tap',points:b})};
image.onpointercancel=()=>held=null;
image.onwheel=e=>{e.preventDefault();const [x,y]=point(e),delta=Math.sign(e.deltaY)*Math.floor(image.naturalHeight*.43);input({op:'swipe',points:[x,y,x,Math.min(image.naturalHeight-1,Math.max(0,y-delta))]})};
for(const id of ['back','tab','enter'])document.getElementById(id).onclick=()=>input({op:id});
document.querySelector('#type').onclick=()=>{const field=document.querySelector('#text');input({op:'type',text:field.value});field.value=''};
document.querySelector('#refresh').onclick=render;setInterval(render,1700);render();
</script></html>"""
class UI(BaseHTTPRequestHandler):
    def log_message(self,*unused): pass
    def send(self,status,mime,body=b''):
        self.send_response(status);self.send_header('Content-Type',mime);self.send_header('Content-Length',str(len(body)));self.send_header('Cache-Control','no-store');self.send_header('Referrer-Policy','no-referrer');self.send_header('X-Frame-Options','DENY');self.send_header('X-Content-Type-Options','nosniff');self.send_header('Content-Security-Policy',"default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src blob:; connect-src 'self'; frame-ancestors 'none'");self.end_headers()
        try:self.wfile.write(body)
        except (BrokenPipeError,ConnectionResetError):pass
    def do_GET(self):
        global size
        if self.headers.get('Host')!=origin[7:]:return self.send(403,'text/plain')
        if self.path=='/':return self.send(200,'text/html; charset=utf-8',html.encode())
        if self.path!='/frame':return self.send(404,'text/plain')
        try:
            with lock:
                if not target(): return self.send(409,'text/plain')
                data=device('exec-out','screencap','-p');size=struct.unpack('>II',data[16:24])
                if not target(): return self.send(409,'text/plain')
            self.send(200,'image/png',data)
        except (subprocess.SubprocessError,ValueError,struct.error):self.send(503,'text/plain')
    def do_POST(self):
        if self.headers.get('Host')!=origin[7:] or self.headers.get('Origin')!=origin or self.path!='/input':return self.send(403,'text/plain')
        try:
            n=int(self.headers.get('Content-Length',0))
            if not 0<n<=512: return self.send(400,'text/plain')
            event=json.loads(self.rfile.read(n));op=event['op']
            with lock:
                if not target():return self.send(409,'text/plain')
                if op in ('tap','swipe'):
                    p=event['points']
                    if len(p)!=(2 if op=='tap' else 4) or any(type(v)!=int or not 0<=v<size[i%2] for i,v in enumerate(p)):return self.send(400,'text/plain')
                    device('shell','input',op,*map(str,p),*(['320'] if op=='swipe' else []))
                elif op in ('back','tab','enter'):device('shell','input','keyevent',{'back':'4','tab':'61','enter':'66'}[op])
                elif op=='type' and re.fullmatch(r'[A-Za-z0-9 @._+-]{1,100}',event.get('text','')):device('shell','input','text',event['text'].replace(' ','%s'))
                else:return self.send(400,'text/plain')
            self.send(204,'text/plain')
        except (ValueError,KeyError,TypeError,subprocess.SubprocessError):self.send(400,'text/plain')
ThreadingHTTPServer(('127.0.0.1',args.port),UI).serve_forever()
