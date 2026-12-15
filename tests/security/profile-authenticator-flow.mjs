// Run only with the isolated profile-review synthetic API.
import {createHmac,randomUUID} from 'node:crypto';
import assert from 'node:assert/strict';
const origin = new URL(process.env.DJL_QA_API_ORIGIN ?? 'http://127.0.0.1:4381');
assert.ok(origin.protocol === 'http:' && origin.hostname === '127.0.0.1' &&
  origin.port && origin.pathname === '/' && !origin.username && !origin.password &&
  !origin.search && !origin.hash, 'Use an isolated loopback test API.');
const headers = { 'content-type': 'application/json', 'X-DJL-Require-Profile': 'mock' };
const profile = await fetch(new URL('/v1/capabilities',origin), {headers,redirect:'error'});
assert.ok(profile.ok && (await profile.json()).profile === 'mock', 'Synthetic profile required.');
const credentials={email:randomUUID()+'@example.test',password:randomUUID()};
const endpoint='/v1/account/authenticator', login='/v1/session/password';
async function call(path,body,token,status=200){
 const r=await fetch(new URL(path,origin),{method:body?'POST':'GET',redirect:'error',headers:{...headers,...(token?{authorization:'Bearer '+token}:{})},body:JSON.stringify(body)});
 const json=await r.json();
 assert.equal(r.status,status,path+' '+r.status+' '+(json.error?.code??''));
 return json;
}
const {token}=await call('/v1/travelers',credentials,null,201);
await call(endpoint,undefined,null,401);
assert.equal((await call(endpoint,undefined,token)).enabled,false);
await call(endpoint,{action:'begin',password:'incorrect'},token,400);
const {secret}=await call(endpoint,{action:'begin',password:credentials.password},token);
const bits=[...secret].map(x=>'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'.indexOf(x).toString(2).padStart(5,'0')).join('');
const key=Buffer.from(bits.match(/.{8}/g).map(x=>parseInt(x,2)));
function otp(offset){
 const msg=Buffer.alloc(8);
 msg.writeBigUInt64BE(BigInt(Math.floor(Date.now()/30000)+offset));
 const hash=createHmac('sha1',key).update(msg).digest();
 return String((hash.readUInt32BE(hash[19]&15)&0x7fffffff)%1000000).padStart(6,'0');
}
// Use only newly registered synthetic accounts. A malformed code and
// a fresh but incorrect code must both be rejected without enabling MFA.
const invalid = ['100005','100006','100007','100008'].find(c=>![-1,0,1].map(otp).includes(c));
await call(endpoint,{action:'confirm',code:'x'},token,400);
await call(endpoint,{action:'confirm',code:invalid},token,400);
assert.equal((await call(endpoint,undefined,token)).enabled,false);
const first=otp(-1);
assert.equal((await call(endpoint,{action:'confirm',code:first},token)).enabled,true);
assert.equal((await call(login,credentials,null,400)).error.field,'code');
await call(login,{...credentials,code:first},null,401);
await call(login,{...credentials,code:invalid},null,401);
const {token:second}=await call(login,{...credentials,code:otp(0)});
assert.equal((await call(endpoint,{action:'disable',password:credentials.password,code:otp(1)},second)).enabled,false);
await call(endpoint,undefined,token,401);
await call(login,credentials);
console.log('Enrollment, invalid codes, required challenge, replay denial, sign-in, disable and session revocation passed');
