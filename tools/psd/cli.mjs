import { importPsd } from './index.mjs';
try {
  const [file,out] = process.argv.slice(2);
  if (!file || !out) throw new Error('Expected a PSD file and destination folder');
  console.log(JSON.stringify(importPsd(file,out)));
} catch (error) {
  console.error('PSD import failed:',error.message);
  process.exitCode = 1;
}
