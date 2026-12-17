// BE2's optional fixed-width state table is data, never executable code.
export const MAGIC = -16777216;
export const VERTEX_OFFSET = 120;

export function readBehavior(values) {
  if (values[21] !== MAGIC) return null;
  const key = values[22], initial = values[23];
  if (values.length < VERTEX_OFFSET || key < 1 || key > 65535 || initial < 1 || initial > 65535)
    throw Error("invalid BE2 behavior header");
  for (let i = 22; i < VERTEX_OFFSET; ++i) {
    if (!Number.isInteger(values[i])) throw Error("invalid BE2 behavior integer");
  }
  const rows = new Map();
  let last = 0, padding = false;
  for (let i = 24; i < VERTEX_OFFSET; i += 8) {
    const [id, primary, secondary, after, next, speed, rgb, lift] = values.subarray(i,i+8);
    if (id === 0) {
      if (primary || secondary || after || next || speed || rgb || lift) throw Error("invalid BE2 behavior padding");
      padding = true;
      continue;
    }
    if (padding || id <= last || id > 65535) throw Error("invalid BE2 behavior order");
    if (after < 0 || after > 65535 || (!after !== !next)) throw Error("invalid BE2 behavior timeout");
    if (Math.abs(speed) > 30 || rgb < -1 || rgb > 16777215 || Math.abs(lift) > 10000)
      throw Error("invalid BE2 behavior output");
    rows.set(id,{primary,secondary,after,next,speed,rgb,lift});
    last = id;
  }
  if (!rows.has(initial)) throw Error("invalid BE2 behavior initial state");
  for (const {primary,secondary,next} of rows.values()) {
    for (const target of [primary,secondary,next]) {
      if (target && !rows.has(target)) throw Error("invalid BE2 behavior target");
    }
  }
  return {key, initial, rows};
}

const stateID = cursor => Math.floor(cursor / (65536 * 360));

// Mirror Wang player_step: stop at the first timeout, then look up the next
// row before consuming the rest. All packed integers are below 2^49.
export function step(cursor,ticks,event,row) {
  let id = stateID(cursor), age = Math.floor(cursor / 360) % 65536, phase = cursor % 360;
  if (event) {
    const target = event === 1 ? row.primary : row.secondary;
    if (target) { id = target; age = 0; }
  } else if (ticks > 0) {
    // A shorter duration after live migration expires on the NEXT tick.
    const count = row.after ? Math.min(ticks, Math.max(1,row.after - age)) : ticks;
    phase = ((phase + row.speed * count) % 360 + 360) % 360;
    age = Math.min(65535, age + count);
    ticks -= count;
    if (row.after && age >= row.after) { id = row.next; age = 0; }
  }
  return ((id * 65536 + age) * 360 + phase) * 256 + ticks;
}

export class Behavior {
  cursor = 0;
  carry = 0;
  table = null;
  get id() { return stateID(this.cursor); }
  get row() { return this.table?.rows.get(this.id); }
  get phase() { return this.cursor % 360; }

  // The commit callback, not preparation, reads the live cursor: inputs may
  // have arrived while GPU uploads and the cache transaction were pending.
  activate(table, cold = false) {
    const retain = !cold && table && table.key === this.table?.key && table.rows.has(this.id);
    if (!retain) {
      this.cursor = (table?.initial ?? 0) * 65536 * 360;
      this.carry = 0;
    }
    this.table = table;
    return Boolean(retain);
  }

  input(event) {
    this.cursor = step(this.cursor,0,event,this.row) / 256;
  }

  advance(ms) {
    this.carry += Math.min(4000,Math.max(0,ms)) * 60;
    let ticks = Math.floor(this.carry / 1000);
    this.carry %= 1000;
    while (ticks > 0) {
      const result = step(this.cursor,ticks,0,this.row);
      this.cursor = Math.floor(result / 256);
      ticks = result % 256;
    }
  }
}
