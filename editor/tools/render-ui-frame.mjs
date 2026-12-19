// Cross-platform software replay used on hosts without System.Drawing.
import fs from 'node:fs';
import path from 'node:path';
import {createRequire} from 'node:module';
import {fileURLToPath} from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, '../..');
const require = createRequire(import.meta.url);
let Resvg;
for (const candidate of [
  path.join(repo, 'tools/icons/node_modules/@resvg/resvg-js'),
  '@resvg/resvg-js'
]) {
  try { ({Resvg} = require(candidate)); break; } catch (e) {}
}
if (!Resvg) {
  console.error('Missing @resvg/resvg-js. Run npm ci in tools/icons first.');
  process.exit(2);
}

const [tracePath, outputPath, ...flags] = process.argv.slice(2);
const contractFonts = flags.includes('-ContractFonts') || flags.includes('--contract-fonts');
if (!tracePath || !outputPath) {
  console.error('Usage: render-ui-frame.mjs <trace.tsv> <output.png> [-ContractFonts]');
  process.exit(2);
}
if (path.extname(outputPath).toLowerCase() !== '.png') {
  console.error('Use a fresh .png output path');
  process.exit(1);
}
if (fs.existsSync(outputPath)) {
  console.error('Use a fresh .png output path');
  process.exit(1);
}
const sourceStat = fs.lstatSync(tracePath);
if (!sourceStat.isFile() || sourceStat.size > 64 * 1024 * 1024) {
  console.error('Expected a regular trace file up to 64 MiB');
  process.exit(1);
}

function splitFields(row, maxFields) {
  const fields = [];
  let start = 0;
  while (fields.length < maxFields - 1 && start <= row.length) {
    const tab = row.indexOf('\t', start);
    if (tab < 0) break;
    fields.push(row.slice(start, tab));
    start = tab + 1;
  }
  fields.push(row.slice(start));
  return fields;
}
function parseDec(value, what) {
  if (!/^-?\d+$/.test(value)) throw new Error(`Invalid numeric ${what}: ${value}`);
  const n = Number(value);
  if (!Number.isSafeInteger(n)) throw new Error(`Invalid numeric ${what}: ${value}`);
  return n;
}
function escapeXml(text) {
  return text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;').replaceAll("'", '&apos;');
}

const arity = {size: 3, box: 6, tri: 8, line: 6, text: 8, clip: 5, font: 3, sprite: 6};
const counts = {box: 0, tri: 0, line: 0, text: 0, clip: 0, font: 0, sprite: 0};
let width = 0, height = 0;
let currentFont = {family: 'BlackEngine Sans', px: 14};
const elements = [];
let clipSerial = 0;
let currentClip = null;
const clipDefs = [];
function closeClip() {
  if (currentClip) { elements.push('</g>'); currentClip = null; }
}
function openClip(x, y, w, h) {
  closeClip();
  const id = `clip${++clipSerial}`;
  clipDefs.push(`<clipPath id="${id}"><rect x="${x}" y="${y}" width="${w}" height="${h}"/></clipPath>`);
  elements.push(`<g clip-path="url(#${id})">`);
  currentClip = id;
}
const spriteCache = {};
function spriteData(index) {
  if (spriteCache[index]) return spriteCache[index];
  const resources = ['assets/sprites.png', 'assets/sprites-night.png', 'templates/previews/sprites.png'];
  const rel = resources[index - 2];
  const full = path.join(repo, rel);
  const data = fs.readFileSync(full).toString('base64');
  spriteCache[index] = `data:image/png;base64,${data}`;
  return spriteCache[index];
}

const rows = fs.readFileSync(tracePath, 'utf8').split(/\r?\n/);
let lineNumber = 0;
let sawSize = false;
for (const row of rows) {
  if (row === '' && lineNumber === rows.length - 1) break;
  lineNumber++;
  if (row.length > 65536 || lineNumber > 1000000) throw new Error('Frame command limit exceeded');
  const p = splitFields(row, 8);
  const op = p[0];
  if (!(op in arity) || p.length !== arity[op]) throw new Error('Unexpected frame command or field count');
  if ((op === 'size') !== (lineNumber === 1)) throw new Error('Expected exactly one leading size record');
  if (op === 'font') {
    if (!['BlackEngine Sans', 'BlackEngine Serif'].includes(p[1]) || !['14', '16'].includes(p[2])) {
      throw new Error('Unsupported private font');
    }
    currentFont = {family: p[1], px: Number(p[2])};
    counts.font++;
    continue;
  }
  const last = op === 'text' ? 6 : p.length - 1;
  const values = [];
  for (let i = 1; i <= last; i++) values[i] = parseDec(p[i], `field ${i}`);
  const x = values[1], y = values[2];
  if (op === 'size') {
    if (x <= 0 || x > 8192 || y <= 0 || y > 8192 || x * y > 36000000) throw new Error('Invalid canvas size');
    width = x; height = y; sawSize = true;
    continue;
  }
  if (!sawSize) throw new Error('Missing canvas size');
  const w = values[3], h = values[4];
  if (op === 'clip') {
    if (w < 0 || h < 0) throw new Error('Invalid clip bounds');
    if (w === 0) { closeClip(); } else { openClip(x, y, w, h); }
    counts.clip++;
    continue;
  }
  const rgb = values[last];
  if (rgb < 0 || rgb > 16777215) throw new Error('Invalid RGB');
  const color = `#${rgb.toString(16).padStart(6, '0')}`;
  if (op === 'box') {
    if (w < 0 || h < 0) throw new Error('Invalid box dimensions');
    elements.push(`<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${color}"/>`);
  } else if (op === 'tri') {
    elements.push(`<polygon points="${x},${y} ${w},${h} ${values[5]},${values[6]}" fill="${color}"/>`);
  } else if (op === 'line') {
    elements.push(`<line x1="${x}" y1="${y}" x2="${w}" y2="${h}" stroke="${color}" stroke-width="1"/>`);
  } else if (op === 'sprite') {
    if (!contractFonts || ![2, 3, 4].includes(rgb) || w < 1 || w > 8192 || h < 1 || h > 8192) {
      throw new Error('Invalid contract sprite');
    }
    elements.push(`<image x="${x}" y="${y}" width="${w}" height="${h}" preserveAspectRatio="none" image-rendering="optimizeSpeed" href="${spriteData(rgb)}"/>`);
  } else if (op === 'text') {
    const fg = values[5];
    if (w <= 0 || h <= 0 || fg < 0 || fg > 16777215) throw new Error('Invalid label');
    const bg = values[6];
    const fgColor = `#${fg.toString(16).padStart(6, '0')}`;
    const text = p[7] ?? '';
    elements.push(`<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${color}"/>`);
    const family = currentFont.family === 'BlackEngine Serif' ? 'Songti SC, Times New Roman, serif' : 'PingFang SC, Hiragino Sans GB, sans-serif';
    const baseline = y + h / 2 + currentFont.px * 0.35;
    elements.push(`<text x="${x}" y="${baseline}" fill="${fgColor}" font-family="${family}" font-size="${currentFont.px}" xml:space="preserve">${escapeXml(text)}</text>`);
  }
  counts[op]++;
}
closeClip();
if (!sawSize || counts.box + counts.tri + counts.line + counts.text === 0) throw new Error('No drawing commands');
const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}"><defs>${clipDefs.join('')}</defs><rect x="0" y="0" width="${width}" height="${height}" fill="#000000"/>${elements.join('')}</svg>`;
let png;
try {
  const resvg = new Resvg(svg, {
    fitTo: {mode: 'original'},
    background: '#000000',
    font: {loadSystemFonts: true, defaultFontFamily: 'PingFang SC'}
  });
  png = resvg.render().asPng();
} catch (e) {
  throw new Error(`SVG rasterization failed: ${e.message}`);
}
fs.writeFileSync(outputPath, png, {flag: 'wx'});
console.log(JSON.stringify({
  ok: true,
  renderer: contractFonts ? 'software-contract-system-fonts' : 'software-replay',
  width, height, commands: counts, path: outputPath
}));
