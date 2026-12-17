// Node: generate raw cases, or independently verify both player traces.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFile, writeFile} from 'node:fs/promises';

const total = 4 * 8 * 64 * 64;
const cases = Buffer.alloc(total * 4);
for (let id = 0; id < total; id++) {
    cases.set([1 + (id >> 15), 1 + ((id >> 12) & 7), (id >> 6) & 63, id & 63], id * 4);
}
const [mode, input, native, web] = process.argv.slice(2);
if (mode === 'generate' && input && !native) {
    await writeFile(input, cases, {flag: 'wx'});
    console.log('Generated', total, 'skill input vectors');
} else if (mode === 'verify' && input && native && web) {
    assert(cases.equals(await readFile(input)), 'Unexpected case file');
    verify(await readFile(native), await readFile(web));
} else {
    throw new Error('skill-matrix.mjs generate cases.bin | verify cases.bin native.bin web.bin');
}

// Closed-form oracle, independent of the Wang step loop. Each pair of
// adjacent bits is a signed axis. Simultaneous edges arrive in bit order:
// right before down, so these vectors cannot complete down/right/cast.
function axis(mask, shift) {
    return ((mask >> (shift + 1)) & 1) - ((mask >> shift) & 1);
}
function clamp(x) { return Math.min(3.1, Math.max(-3.1, x)); }
function verify(a, b) {
    for (const trace of [a, b]) assert.equal(trace.length, total * 144, 'Incorrect trace length');
    let maxDelta = 0, pickups = 0, dashes = 0;
    for (let id = 0; id < total; id++) {
        const [speed, hold, held, release] = cases.subarray(id * 4, id * 4 + 4);
        const n = speed * hold;
        const charged = n >= 24;
        if (charged) dashes++;
        let x = n * axis(held, 0) * 0.08;
        let z = n * axis(held, 2) * 0.08;
        let turn = n * axis(held, 4);
        for (let phase = 0; phase < 3; phase++) {
            if (phase === 1) {
                // The first substep moves and dashes, hitting the wall before
                // later substeps can walk back away from it at speeds 2–4.
                const dx = axis(release, 0) * 0.08;
                x = clamp(clamp(x + dx + (charged ? 1.92 : 0)) + (speed - 1) * dx);
                z = clamp(z + speed * axis(release, 2) * 0.08);
                turn += speed * axis(release, 4);
            }
            const age = phase * speed;
            const time = (n + age) / 60;
            const lift = phase === 0 ? (charged ? 0.35 : 0) :
                charged ? 0 : (n <= 8 ? 0.65 : 0.95) * Math.sin(Math.PI * age / 21);
            const first = phase === 2 && Math.hypot(x - 2.2, z) < 0.95;
            const hit = phase === 2 && (first || Math.hypot(x + 2.2, z - 0.8) < 0.95 || Math.hypot(x, z + 2.4) < 0.95);
            if (hit) pickups++;
            const expected = [
                turn * 1.6 / 60, Number(hit), hit ? 1 - (speed - 1) / 30 : 0, 3,
                x, 0.55 + 0.07 * Math.sin(time * 3) + lift, z, 0.35 * Math.sin(time * 1.1),
                2.2, 0.55, 0, first ? 100 : 0
            ];
            for (let slot = 0; slot < 12; slot++) {
                const offset = id * 144 + phase * 48 + slot * 4;
                const left = a.readFloatLE(offset), right = b.readFloatLE(offset);
                const delta = Math.abs(left - right);
                maxDelta = Math.max(delta, maxDelta);
                if (!(Math.max(delta, Math.abs(left - expected[slot]), Math.abs(right - expected[slot])) <= 1e-5)) {
                    throw new Error(JSON.stringify({id, speed, hold, held, release, phase, slot,
                        expected: expected[slot], native: left, web: right}));
                }
            }
        }
    }
    const sha = data => createHash('sha256').update(data).digest('hex');
    console.log(JSON.stringify({cases: total, dashes, pickups, maxDelta, native: sha(a), web: sha(b)}));
}
