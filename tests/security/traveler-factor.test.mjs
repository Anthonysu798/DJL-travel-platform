import test from 'node:test';
import assert from 'node:assert/strict';
import { base32, acceptStep } from '../../services/api/src/security/totp.mjs';
test('authenticator accepts RFC 6238 six-digit suffix once, rejects replay, stale codes and malformed input',()=>{
 const key=Buffer.from('12345678901234567890');
 assert.equal(base32(key),'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ');
 assert.equal(acceptStep(key,'287082',null,59000),1);
 assert.equal(acceptStep(key,'287082',1,59000),null);
 assert.equal(acceptStep(key,'287082',null,121000),null);
 for(const code of [null,123456,'','2870820','287083']) assert.equal(acceptStep(key,code,null,59000),null);
});
