import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const root=new URL('../../packages/i18n/',import.meta.url);
const read=path=>JSON.parse(readFileSync(new URL(path,root),'utf8'));
test('all six offline service answers ship identically on both clients and in every catalog',()=>{
  execFileSync('python3',[fileURLToPath(new URL('generate-help.py',root)),'--check']);
  const topics=read('booking-help.json');
  assert.deepEqual(Object.keys(topics),['receipt','cancellation','pending','refund','checkIn','carReturn']);
  for(const locale of ['fr','es','zh-Hans','zh-Hant']){
    const messages=read('messages/'+locale+'.json');
    for(const {title,body} of Object.values(topics)){
      for(const key of [title,body])assert.ok(messages[key]?.trim() && messages[key]!==key,locale+' '+title);
    }
  }
  assert.match(topics.refund.body,/pending.*settled.*payment method/);
  assert.doesNotMatch(JSON.stringify(topics),/https?:|mailto:|tel:|live chat|talk to an agent|[0-9]+ business days/i);
});
