import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createValidator} from '../../packages/contracts/schema-validator.mjs';
const read=name=>JSON.parse(readFileSync(new URL('../../packages/contracts/'+name,import.meta.url)));
test('Travel platform examples match their published schemas',()=>{
  const spec=read('openapi.json');
  const validate=createValidator(spec);
  for(const [name,item] of Object.entries(read('platform-examples/v1.3.json'))){
    const schema=spec.components.schemas[name];
    assert.ok(schema,name);
    assert.deepEqual(validate(schema,item),[],name);
  }
});
