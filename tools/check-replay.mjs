import { statSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fromPng } from './texture-import.mjs';

const [, , root, id] = process.argv;
if (!['demo2d','demo3d'].includes(id)) throw Error('Unsupported replay');
for (const tag of ['start','mid','end']) {
  const file = join(root, id + '-' + tag + '.png');
  if (statSync(file).size > 32*1024*1024) throw Error('Oversized replay');
  const image = fromPng(readFileSync(file));
  if (!image.subarray(12).some((v,i) => i%4 !== 3 && v !== 0)) throw Error('Empty frame: ' + tag);
}
