import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
import { readFile } from 'node:fs/promises';
import { unavailable } from '../../errors.mjs';

export const localMedia = fileURLToPath(new URL('../../../../../artifacts/local/discovery-media/', import.meta.url));
export const widths = [320,640,960,1440];
export function mediaURL(config, key) {
  if (!config.mediaOrigin) return '/v1/media/'+key;
  const base = new URL(config.mediaOrigin);
  if (base.protocol !== 'https:' || base.username || base.password || base.search || base.hash) throw unavailable();
  return base.href.replace(/\/$/,'')+'/'+key+'.webp';
}
export async function servePhoto(config, key) {
  if (!/^[a-f0-9]{64}-(320|640|960|1440)$/.test(key)) throw unavailable();
  const bytes = await readFile(join(config.mediaRoot || localMedia,key+'.webp')).catch(()=>null);
  if (!bytes) throw unavailable();
  return {status:200, bytes, etag:'"'+key+'"'};
}
