import test from 'node:test';
import assert from 'node:assert/strict';
import {guidePage} from '../../services/api/src/modules/discovery/guide.mjs';
import {prepare} from '../../services/api/scripts/publish-discovery.mjs';
test('public guide pages are stable, deduplicated, priced nowhere and searchable',async()=>{
 const release=await prepare();
 const page=q=>guidePage(release,{},q);
 const first=page({limit:'7'});
 assert.equal(first.items.length,7);
 assert.ok(first.total>24);
 const ids=new Set();let cursor;
 do{
 const next=page({limit:'7',cursor});
 for(const row of next.items){assert.ok(row.source.startsWith('https:'));assert.ok(row.credit);assert.equal(row.price,undefined);assert.ok(!ids.has(row.id));ids.add(row.id);}
 cursor=next.nextCursor;
 }while(cursor);
 assert.equal(ids.size,first.total);
 assert.equal(page({q:'quebec'}).items[0].id,'quebec-city');
 assert.ok(page({region:'Africa'}).items.length);
 assert.throws(()=>page({cursor:'bad'}));
 assert.throws(()=>page({limit:999}));
});

test('all current guide entries have editorial copy in each mobile locale', async () => {
  const {readFile} = await import('node:fs/promises');
  const {destinations} = JSON.parse(await readFile(new URL('../../packages/travel-data/catalog.json', import.meta.url)));
  for (const locale of ['es','fr','zh-Hans','zh-Hant']) {
    const copy = JSON.parse(await readFile(new URL('../../packages/i18n/messages/'+locale+'.json', import.meta.url)));
    for (const {name,country,guide} of destinations) {
      for (const key of [name,country,guide.region,guide.idea,guide.plan]) {
        assert.ok(copy[key]?.trim(), locale+' is missing '+key);
      }
    }
  }
});
