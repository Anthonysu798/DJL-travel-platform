import {createHmac,timingSafeEqual} from 'node:crypto';

// Domain-separated key. The database stores only a fresh nonce per enrollment.
export function factorKey(config, alias, nonce) {
  return createHmac('sha256',config.lookupKey).update('traveler-totp:v1:'+alias+':').update(nonce).digest().subarray(0,20);
}

export function base32(key) {
  const bits = [...key].map(byte => byte.toString(2).padStart(8,'0')).join('');
  return bits.match(/.{5}/g).map(group=>'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'[parseInt(group,2)]).join('');
}

export function acceptStep(key, code, previous, millis=Date.now()) {
  if(typeof code!=='string'||!/^\d{6}$/.test(code)) return null;
  const current=Math.floor(millis/30000);
  for(const step of [current,current-1,current+1]) {
    if(previous!=null && step<=Number(previous)) continue;
    const counter=Buffer.alloc(8);
    counter.writeBigUInt64BE(BigInt(step));
    const mac=createHmac('sha1',key).update(counter).digest();
    const value=(mac.readUInt32BE(mac[19]&15)&0x7fffffff)%1000000;
    if(timingSafeEqual(Buffer.from(String(value).padStart(6,'0')),Buffer.from(code))) return step;
  }
  return null;
}
