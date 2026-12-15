import {mockConfig} from './config.mjs';
import {openDatabase} from './db.mjs';
import {retainSyntheticData} from './workers/retention.mjs';
const config=mockConfig(),db=openDatabase(config.databaseUrl);
try {console.log(JSON.stringify(await retainSyntheticData(db,config.now())));}
finally {await db.end();}
