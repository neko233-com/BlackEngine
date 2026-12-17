// Check lengths before ag-psd allocates a bitmap. PSD v1 RGB8 uses 32-bit
// section lengths, 16-bit PackBits row lengths and one sample per byte.
export const MAX_FILE = 96 * 1024 * 1024;
const MAX_PIXELS = 32 * 1024 * 1024;

export function requireValid(ok, message) {
  if (!ok) throw new Error(message);
}

function checkChannels(data, width, rows) {
  if (width === 0 && rows === 0 && !data.length) return;
  const compression = data.readUInt16BE(0);
  if (compression === 0) {
    requireValid(data.length === 2 + width * rows, 'Invalid raw channel length');
    return;
  }
  requireValid(compression === 1, 'Only raw and PackBits RLE channels are supported');
  let offset = 2 + rows * 2;
  for (let row = 0; row < rows; row++) {
    const end = offset + data.readUInt16BE(2 + 2 * row);
    requireValid(end <= data.length, 'Truncated RLE channel');
    let decoded = 0;
    while (offset < end) {
      const code = data[offset++];
      if (code < 128) {
        offset += code + 1;
        decoded += code + 1;
      } else if (code !== 128) {
        offset++;
        decoded += 257 - code;
      }
    }
    requireValid(offset === end && decoded === width, 'Invalid PackBits row');
  }
  requireValid(offset === data.length, 'Unexpected channel bytes');
}

export function validatePsd(bytes) {
  requireValid(Buffer.isBuffer(bytes) && bytes.length >= 40 && bytes.length <= MAX_FILE, 'Expected a PSD buffer of at most 96 MiB');
  requireValid(bytes.toString('latin1', 0, 4) === '8BPS' && bytes.readUInt16BE(4) === 1 &&
    bytes.subarray(6, 12).every(x => !x), 'Expected PSD v1, not PSB');
  const channels = bytes.readUInt16BE(12);
  const height = bytes.readUInt32BE(14), width = bytes.readUInt32BE(18);
  requireValid((channels === 3 || channels === 4) && bytes.readUInt16BE(22) === 8 &&
    bytes.readUInt16BE(24) === 3, 'Only 8-bit RGB(A) PSD is supported');
  requireValid(height && width && height <= 8192 && width <= 8192 && height * width <= MAX_PIXELS, 'Canvas exceeds size limit');

  let p = 26;
  function sectionEnd(limit) {
    const length = bytes.readUInt32BE(p);
    p += 4;
    requireValid(p + length <= limit, 'Truncated PSD section');
    return p + length;
  }
  p = sectionEnd(bytes.length); // color mode data
  p = sectionEnd(bytes.length); // image resources
  const maskEnd = sectionEnd(bytes.length);
  const layersEnd = sectionEnd(maskEnd);
  const count = Math.abs(bytes.readInt16BE(p));
  p += 2;
  requireValid(count > 0 && count <= 1024, 'Expected layered PSD (1–1024 records)');
  let area = 0;
  const planes = [];
  for (let i = 0; i < count; i++) {
    const top = bytes.readInt32BE(p), left = bytes.readInt32BE(p+4);
    const h = bytes.readInt32BE(p+8) - top, w = bytes.readInt32BE(p+12) - left;
    const n = bytes.readUInt16BE(p+16);
    p += 18;
    area += w * h;
    requireValid(w >= 0 && h >= 0 && w <= 8192 && h <= 8192 && Math.abs(top) <= 32768 &&
      Math.abs(left) <= 32768 && area <= MAX_PIXELS, 'Invalid or excessive layer bounds');
    requireValid(n <= 4, 'Extra channels and masks are not supported');
    const ids = new Set();
    for (let j = 0; j < n; j++) {
      const id = bytes.readInt16BE(p);
      requireValid(id >= -1 && id <= 2 && !ids.has(id), 'Duplicate or unsupported channel');
      ids.add(id);
      planes.push({ w, h, size: bytes.readUInt32BE(p+2) });
      p += 6;
    }
    if (w * h) requireValid(ids.has(0) && ids.has(1) && ids.has(2), 'Missing RGB channel');
    requireValid(bytes.toString('latin1', p, p+4) === '8BIM', 'Invalid layer signature');
    p += 12;
    p = sectionEnd(layersEnd);
  }
  for (const { w, h, size } of planes) {
    requireValid(p + size <= layersEnd, 'Truncated layer channel');
    checkChannels(bytes.subarray(p, p + size), w, h);
    p += size;
  }
  requireValid(layersEnd - p <= 3 && p <= layersEnd && bytes.subarray(p,layersEnd).every(x => !x), 'Unexpected layer padding');
  checkChannels(bytes.subarray(maskEnd), width, height * channels);
  return { width, height };
}
