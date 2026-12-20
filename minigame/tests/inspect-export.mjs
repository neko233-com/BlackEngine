// Exercise media and package gates without touching the pristine exports.
import {strict as assert} from 'node:assert';
import {cpSync,mkdtempSync,writeFileSync,readFileSync,rmSync,realpathSync} from 'node:fs';
import {join,dirname,basename} from 'node:path';
import {cook} from '../../tools/audio-import.mjs';
import {inspect} from '../package.mjs';

const [dir,platform,bank]=process.argv.slice(2);
const expected=inspect(dir,platform);
assert((platform==='wechat'?['auto','webgpu','webgl2']:['webgpu']).includes(expected.backend));
for (const name of ['webgpu.js','post.js'])
  assert.doesNotMatch(readFileSync(join(dir,name),'utf8'),/webgl|webview/i);
assert.throws(()=>inspect(dir,platform==='wechat'?'douyin':'wechat'),/host/);
const parent=realpathSync(dirname(dir));
const scratch=mkdtempSync(join(parent,'be-copy-'));
try {
  cpSync(dir,scratch,{recursive:true});
  // Round-trip the cue files through the engine audio importer.
  const doc=JSON.parse(readFileSync(bank,'utf8'));
  const configMatch=/const config=(\{.*?\});/.exec(readFileSync(join(dir,'game.js'),'utf8'));
  assert(configMatch,'game.js config missing');
  const config=JSON.parse(configMatch[1]);
  assert(config.audio && config.audio['1'],'audio cue path missing');
  const recipe=join(scratch,'cues.json');
  writeFileSync(recipe,JSON.stringify({format:doc.format,clips:doc.clips.map(({id})=>({id,wav:config.audio[id]||('assets/'+id+'.wav')}))}));
  assert.deepEqual(cook(recipe),cook(bank));
  assert.throws(()=>inspect(scratch,platform),/unexpected package files/);
  rmSync(recipe);
  for (const [path,edit,pattern] of [
    ['game.js',data=>data.toString().replace('assets/sprites.png','../sprites.png'),/resource references/],
    ['game.js',data=>data.toString().replace(config.audio['1'],'../1.wav'),/cue reference/],
    ['game.js',data=>data.toString().replace('"backend":"'+expected.backend+'"','"backend":"webgl"'),/host backend/],
    ...(expected.backend!=='webgpu' ? [['webgl2.js',()=>Buffer.from('throw Error()'),/Unexpected runtime/]] : []),
    ['game.js',data=>data.toString().replace('assets/sprites.bin','../sprites.bin'),/resource references/],
    ['webgpu.js',()=>Buffer.from('throw Error()'),/Unexpected runtime/],
    ['post.js',()=>Buffer.from('throw Error()'),/Unexpected runtime/],
    ['game.js',data=>data.toString().replace('"post":','"post":{"enabled":true},"removed":'),/Invalid be\.post/],
    ...(expected.post ? [
      ['game.js',data=>data.toString().replace(/"contrast":\d+/,'"contrast":513'),/Invalid post setting: contrast/],
      ['game.js',data=>data.toString().replace('"brightness":','"brightness":12,"brightness":'),/resource references/],
    ] : []),
    ['assets/sprites.bin',data=>{const copy=Buffer.from(data);copy[42]^=1;return copy;},/RGBA atlas mismatch/],
    ['game.json',()=>Buffer.from('{}'),/configuration|subpackage/],
    ['project.config.json',()=>Buffer.from('{}'),/title/],
    [''+config.audio['1'],()=>Buffer.from('RIFF'),/Invalid WAV/],
    ['assets/sprites.png',()=>Buffer.from('not PNG'),/signature/],
    ['runtime.js',()=>Buffer.from('throw Error()'),/Unexpected runtime/],
    ['gameplay.js',()=>Buffer.from('function broken('),SyntaxError],
    ['gameplay.js',data=>Buffer.concat([data,Buffer.from('\nrequire("extra");')]),/dynamic loader/],
    ['gameplay.js',()=>Buffer.alloc(16*1024*1024,32),/budget/],
  ]) {
    const file=join(scratch,path);
    const original=readFileSync(file);
    writeFileSync(file,edit(original));
    assert.throws(()=>inspect(scratch,platform),pattern);
    writeFileSync(file,original);
  }
  assert.deepEqual(inspect(scratch,platform),expected);
} finally {
  assert.equal(dirname(realpathSync(scratch)),parent);
  assert.match(basename(scratch),/^be-copy-[a-zA-Z0-9]{6}$/);
  rmSync(scratch,{recursive:true});
}
