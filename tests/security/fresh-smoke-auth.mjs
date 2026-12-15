import assert from 'node:assert/strict';
import { openDatabase } from '../../services/api/src/db.mjs';
import { mockConfig } from '../../services/api/src/config.mjs';
import { provisionStaff } from './staff-authenticator.mjs';

const aliases=['support','finance','manager','risk_analyst'];
const database=openDatabase(mockConfig().databaseUrl);
const apiPort=Number(process.env.DJL_LOCAL_API_PORT??4300);
const origin='http://127.0.0.1:'+apiPort;
try {
  const existing=await database.query('SELECT 1 FROM sec_passkeys WHERE alias=ANY($1::text[])',[aliases]);
  if (existing.rowCount) throw new Error('Staff smoke fixtures require fresh identities with no enrolled passkeys.');
  async function request(path, {token,body}={}) {
    const response=await fetch(origin+path,{
      method:body?'POST':'GET',
      headers:{ ...(token?{Authorization:'Bearer '+token}:{}),'Content-Type':'application/json'},
      ...(body?{body:JSON.stringify(body)}:{}),
    });
    return {status:response.status,data:await response.json()};
  }
  const sessions={};
  for (const alias of aliases) {
    const authenticator=await provisionStaff(request,database,alias);
    const session=await authenticator.signIn();
    assert.equal(session.status,200);
    assert.equal((await authenticator.stepUp(session.data.token)).status,200);
    sessions[alias]=session.data.token;
  }
  // Bootstrap credentials move directly through a captured subprocess pipe.
  process.stdout.write(JSON.stringify(sessions));
} finally { await database.end(); }
