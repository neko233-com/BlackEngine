// BlackEngine - web bridge skeleton (Node or browser), ESM.
//
// Mirrors the Wang-side protocols:
//   src/web/ws_bridge.wang       BridgeEncode / BridgeDecode / WebSocket*
//   src/web/local_storage.wang   LocalStorageToText / LocalStorageFromText
//
// Encode/decode are deterministic and need no browser API. Real
// WebSocket/localStorage access is optional: when the host does not expose
// them the self-check prints SKIP (never FAIL). Node 18+ has neither global
// WebSocket nor global localStorage in the default runtime.
//
// Limitation: Wang has no try/catch, so BridgeDecode must only receive
// well-formed frames from this bridge. JSON.parse on malformed text inside
// braces is fatal on the Wang side; this JS decoder is more defensive.

const VERSION = 1;

// --- WebSocket NDJSON envelope: {"v":1,"seq":<n>,"t":<kind>,"p":<text>} ---
// Key order matches Wang json.put order (v, seq, t, p).
export function encodeFrame(seq, t, p) {
  return JSON.stringify({ v: VERSION, seq: seq, t: t, p: p });
}

export function decodeFrame(line) {
  const trimmed = String(line == null ? "" : line).trim();
  if (trimmed.length === 0 || !trimmed.startsWith("{")) {
    return { ok: false, seq: -1, t: "", p: "", error: "frame: expected a JSON object" };
  }
  let o;
  try {
    o = JSON.parse(trimmed);
  } catch (_) {
    return { ok: false, seq: -1, t: "", p: "", error: "frame: malformed JSON" };
  }
  if (!o || typeof o !== "object" || o.v !== VERSION) {
    return { ok: false, seq: -1, t: "", p: "", error: "frame: unsupported version" };
  }
  if (!("seq" in o) || typeof o.t !== "string" || typeof o.p !== "string") {
    return { ok: false, seq: -1, t: "", p: "", error: "frame: missing field" };
  }
  return { ok: true, seq: Number(o.seq), t: o.t, p: o.p, error: "" };
}

// --- LocalStorage NDJSON lines: {"k":<key>,"v":<value>} ---
export function encodeEntry(k, v) {
  return JSON.stringify({ k: k, v: v });
}

export function decodeEntry(line) {
  const trimmed = String(line == null ? "" : line).trim();
  if (trimmed.length === 0 || !trimmed.startsWith("{")) return null;
  let o;
  try { o = JSON.parse(trimmed); } catch (_) { return null; }
  if (!o || typeof o.k !== "string" || typeof o.v !== "string") return null;
  return { k: o.k, v: o.v };
}

export function entriesToText(entries) {
  return entries.map((e) => encodeEntry(e.k, e.v)).join("\n");
}

export function textToEntries(text) {
  return String(text || "").split("\n").map(decodeEntry).filter(Boolean);
}

// Returns null when the browser's localStorage is absent. Prefix isolates
// BlackEngine keys; keys()/clear() only ever touch prefixed entries.
export function createLocalStorageFacade(prefix = "be:") {
  const ls = globalThis.localStorage;
  if (!ls) return null;
  const full = (k) => prefix + k;
  const ownKeys = () => {
    const out = [];
    for (let i = 0; i < ls.length; i++) {
      const k = ls.key(i);
      if (k !== null && k.startsWith(prefix)) out.push(k.slice(prefix.length));
    }
    return out.sort();
  };
  return {
    get(k) {
      const raw = ls.getItem(full(k));
      return raw === null ? { found: false, value: "" } : { found: true, value: raw };
    },
    set(k, v) { ls.setItem(full(k), v); return true; },
    remove(k) {
      const had = ls.getItem(full(k)) !== null;
      ls.removeItem(full(k));
      return had;
    },
    keys: ownKeys,
    size() { return ownKeys().length; },
    clear() { for (const k of ownKeys()) ls.removeItem(full(k)); },
    toText() { return entriesToText(ownKeys().map((k) => ({ k: k, v: ls.getItem(full(k)) }))); },
    fromText(text) {
      for (const e of textToEntries(text)) ls.setItem(full(e.k), e.v);
      return ownKeys().length;
    },
  };
}

// Returns null when the browser's WebSocket is absent. The caller owns the
// sequence counter so frames stay byte-identical with Wang BridgeEncode.
export function createWebSocketBridge(url, onFrame) {
  const WS = globalThis.WebSocket;
  if (!WS) return null;
  const ws = new WS(url);
  ws.onmessage = (ev) => {
    const f = decodeFrame(ev.data);
    if (f.ok && typeof onFrame === "function") onFrame(f);
  };
  return {
    raw: ws,
    send(seq, t, p) { ws.send(encodeFrame(seq, t, p)); return true; },
    queue(line) { return decodeFrame(line).ok; },
    close() { ws.close(); },
  };
}

// Offline self-check: protocol always runs; browser capabilities SKIP.
export function selfCheck() {
  const a = encodeFrame(7, "msg", "hello");
  const b = decodeFrame(a);
  const ok = a === '{"v":1,"seq":7,"t":"msg","p":"hello"}' && b.ok && b.seq === 7 && b.t === "msg" && b.p === "hello";
  console.log(`${ok ? "PASS" : "FAIL"} | bridge protocol encode/decode | ${a}`);
  const e = entriesToText([{ k: "b", v: "2" }, { k: "a", v: "1" }]);
  const rt = JSON.stringify(textToEntries(e)) === JSON.stringify([{ k: "b", v: "2" }, { k: "a", v: "1" }]);
  console.log(`${rt ? "PASS" : "FAIL"} | bridge storage entry round-trip | ${e.replaceAll("\n", " ; ")}`);
  const inBrowser = typeof document !== "undefined" && typeof window !== "undefined";
  console.log(inBrowser && globalThis.localStorage ? "PASS | browser localStorage present" : "SKIP | no browser localStorage verified (Node global APIs do not count)");
  console.log(inBrowser && globalThis.WebSocket ? "PASS | browser WebSocket present" : "SKIP | no browser WebSocket connection verified (Node global WebSocket does not count)");
  return ok && rt ? 0 : 1;
}

selfCheck();