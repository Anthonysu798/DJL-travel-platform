// Pair one local review tab to synthetic Chromium contexts. No session or
// passkey material enters the viewing page. No navigation to external sites.
import {createServer} from 'node:http';
import {randomBytes,randomUUID,timingSafeEqual} from 'node:crypto';
import {existsSync,readFileSync,unlinkSync} from 'node:fs';
import {resolve} from 'node:path';
// The one console selector this viewer uses (the focused decision or role select) comes from the staff selector
// contract (PM decision 38; joined with PM decision 51f).
import * as ui from './lib/staff-selectors.mjs';
let address,base,cookieName;
const approval=resolve('artifacts/local/staff-view-allow');
const html=`<!doctype html><meta charset="utf-8"><title>DJL staff QA browser</title><style>*{box-sizing:border-box}body{margin:0;background:#252623;color:white;font:14px system-ui}main{display:flex;gap:10px;align-items:flex-start;padding:8px}article{width:min(calc(100vw - 215px),1240px)}img{display:block;width:100%;height:auto;cursor:pointer}aside{width:190px}button,input,select{width:100%;margin:3px 0;min-height:32px}#keys{display:grid;grid-template-columns:1fr 1fr}p{overflow-wrap:anywhere}label{display:block;margin-top:8px}</style>
<main><article><img id="frame" alt="Live staff Chromium page" draggable="false"></article><aside><strong>Staff browser QA</strong><p id="status"></p><label>Isolated profile<select id="role"></select></label><label>Staff path<input id="path" value="/staff"></label><button id="go">Open staff path</button><label>Text or option label<input id="text"></label><button id="type">Type at focus</button><button id="option">Select option</button><div id="keys"></div><button id="refresh">Refresh frame</button></aside></main>
<script>
const el=id=>document.getElementById(id),img=el('frame'),status=el('status');let busy=false,paired=false,url='';
async function setup(){const state=await (await fetch('/state')).json();if(!state.paired){status.textContent='Operator pairing ID '+state.id;return}if(!paired){paired=true;el('role').replaceChildren(...state.roles.map(s=>new Option(s,s)));el('role').value=state.active}status.textContent='Profile: '+state.active+' · '+state.path}
async function draw(){if(busy)return;busy=true;try{if(!paired)await setup();if(!paired)return;const r=await fetch('/frame');if(r.ok){const next=URL.createObjectURL(await r.blob());img.src=next;if(url)URL.revokeObjectURL(url);url=next;}}finally{busy=false}}
async function act(op,arg){const r=await fetch('/input',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({op,arg})});if(!r.ok)status.textContent='Action unavailable';else{await setup();await draw()}}
img.onclick=e=>{let b=img.getBoundingClientRect();act('tap',[Math.floor((e.clientX-b.left)*img.naturalWidth/b.width),Math.floor((e.clientY-b.top)*img.naturalHeight/b.height)])};
img.onwheel=e=>{e.preventDefault();act('scroll',e.deltaY>0?520:-520)};
el('role').onchange=e=>act('role',e.target.value);el('go').onclick=()=>act('go',el('path').value);el('type').onclick=()=>{act('type',el('text').value);el('text').value=''};el('option').onclick=()=>{act('option',el('text').value);el('text').value=''};el('refresh').onclick=draw;
for(const key of ['Tab','Enter','ArrowDown','ArrowUp','Space','Backspace','Back','Reload']){const b=document.createElement('button');b.textContent=key;b.onclick=()=>act('key',key);el('keys').append(b)}
setInterval(draw,1400);draw();
</script>`;
export function staffView(profiles,origin){
  const pending=new Map();let authorized='',active=profiles.keys().next().value;
  if(existsSync(approval))unlinkSync(approval);
  const server=createServer(async(req,res)=>{
    const send=(status,mime,body='')=>{res.writeHead(status,{'Content-Type':mime,'Cache-Control':'private, no-store','X-Frame-Options':'DENY','Referrer-Policy':'no-referrer','X-Content-Type-Options':'nosniff','Content-Security-Policy':"default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src blob:; connect-src 'self'; frame-ancestors 'none'"});res.end(body)};
    try{
      if(req.headers.host!==address || req.headers.origin && req.headers.origin!==base)return send(403,'text/plain');
      let cookie=(req.headers.cookie||'').split('; ').find(v=>v.startsWith(cookieName+'='))?.slice(cookieName.length+1);
      if(req.method==='GET' && req.url==='/'){
        if(!cookie || (!pending.has(cookie)&&cookie!==authorized)){
          cookie=randomBytes(32).toString('hex');if(pending.size>32)pending.clear();pending.set(cookie,randomUUID());
          res.setHeader('Set-Cookie',cookieName+'='+cookie+'; Path=/; HttpOnly; SameSite=Strict; Max-Age=7200');
        }
        return send(200,'text/html; charset=utf-8',html);
      }
      if(existsSync(approval)){
        const id=readFileSync(approval,'utf8').trim();unlinkSync(approval);
        for(const [key,requestId] of pending){if(id===requestId){authorized=key;pending.clear();break}}
      }
      const paired=!!authorized&&cookie?.length===authorized.length&&timingSafeEqual(Buffer.from(cookie),Buffer.from(authorized));
      const page=profiles.get(active);
      if(req.method==='GET'&&req.url==='/state')return send(200,'application/json',JSON.stringify(paired?{paired:true,roles:[...profiles.keys()],active,path:new URL(page.url()).pathname}:{paired:false,id:pending.get(cookie)||'Reload the viewer'}));
      if(!paired)return send(403,'text/plain');
      if(req.method==='GET'&&req.url==='/frame'){
        if(new URL(page.url()).origin!==origin)return send(409,'text/plain');
        return send(200,'image/png',await page.screenshot({timeout:4000}));
      }
      if(req.method!=='POST'||req.url!=='/input'||req.headers.origin!==base)return send(403,'text/plain');
      const chunks=[];let len=0;for await(const b of req){len+=b.length;if(len>1024)return send(400,'text/plain');chunks.push(b)}
      const {op,arg}=JSON.parse(Buffer.concat(chunks));
      if(op==='role'&&profiles.has(arg))active=arg;
      else if(op==='go'&&typeof arg==='string'&&/^\/staff(?:\/[a-zA-Z0-9_-]+)*$/.test(arg))await page.goto(origin+arg,{waitUntil:'domcontentloaded',timeout:6000});
      else if(op==='tap'&&Array.isArray(arg)&&arg.length===2&&arg.every(Number.isInteger)&&arg[0]>=0&&arg[0]<1240&&arg[1]>=0&&arg[1]<820)await page.mouse.click(...arg);
      else if(op==='scroll'&&[520,-520].includes(arg))await page.mouse.wheel(0,arg);
      else if(op==='type'&&typeof arg==='string'&&arg.length<=500)await page.keyboard.insertText(arg);
      else if(op==='option'&&typeof arg==='string'&&arg.length<=90)await page.locator(ui.focusedSelect).selectOption({label:arg},{timeout:2000});
      else if(op==='key'&&['Tab','Enter','ArrowDown','ArrowUp','Space','Backspace'].includes(arg))await page.keyboard.press(arg);
      else if(op==='key'&&arg==='Back')await page.goBack({waitUntil:'domcontentloaded',timeout:5000});
      else if(op==='key'&&arg==='Reload')await page.reload({waitUntil:'domcontentloaded',timeout:5000});
      else return send(400,'text/plain');
      return send(204,'text/plain');
    }catch{if(!res.headersSent)send(409,'text/plain');else res.end()}
  });
  server.listen(0,'127.0.0.1',()=>{address='127.0.0.1:'+server.address().port;cookieName='djl_staff_qa_'+server.address().port;base='http://'+address;console.log('Paired staff viewer '+base);});return server;
}
