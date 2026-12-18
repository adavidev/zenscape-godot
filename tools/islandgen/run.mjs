// node run.mjs [seed] [outDir]  -> island.json + island-preview.png
import { generateIsland, toContractJSON, TERRAIN, VEGETATION, STYLE } from './islandgen.js';
import { generateWorld } from './worldgen.js';
import { writeFileSync, mkdirSync } from 'node:fs';
import { deflateSync } from 'node:zlib';

const seed = +(process.argv[2] ?? 1337);
const out = process.argv[3] ?? '.';
// round | long | twin | caldera (default: from the seed) | archipelago[:LAYOUT] | adriatic[:LAYOUT]
// (archipelago: satellites, chain, arc, ring, scatter, twins; adriatic: dalmatian,
// kornati, channels; default: from the seed) | world[:NATIONS] (a world map of
// rival island nations, worldgen.js; 1280 x 1280 cells, 4 nations by default)
const [shape, layout] = (process.argv[4] ?? '').split(':').map((s) => s || undefined);
mkdirSync(out, { recursive: true });
const world = shape === 'world' ? generateWorld({ seed, nations: layout ? +layout : undefined }) : generateIsland({ seed, shape, layout });
const json = toContractJSON(world);
if (world.nations) json.nations = world.nations;
writeFileSync(`${out}/island.json`, JSON.stringify(json));
console.log(JSON.stringify(world.stats, null, 1));

// ---- preview PNG (2x scale, hillshaded) ----
const { width: W, height: H, heights, terrain, vegetation, road, style, plots } = world;
const hex = (h) => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)];
const TC = { sea: '#1F8FA6', beach: '#E8D9B5', cliff: '#8C5A44', terrace: '#A08A5E', buildable: '#8E9460', rock: '#A39E93', harbor: '#BFB5A3' };
const VC = { olive: '#6F7D4A', cypress: '#2F4A2A', maquis: '#5E6B3A', vineyard: '#7A8A3A', stone_pine: '#3D5A30', prickly_pear: '#7FA36A', wheat: '#D9B65A' };
const SC = { greek_cycladic: '#F5F3EE', italian_amalfi: '#E3B04B', italian_ligurian: '#E7A3A0', hydra_stone: '#9A9387', dalmatian_stone: '#D9CBB0' };
const S = W > 700 ? 1 : 2, PW = W * S, PH = H * S;
const px = new Uint8Array(PW * PH * 3);
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
  const i = y * W + x, h = heights[i], t = TERRAIN[terrain[i]];
  let c = hex(TC[t]);
  if (t === 'sea') { const k = Math.max(0, Math.min(1, -h / 30)); c = [c[0] * (1 - k) + 11 * k + (h > -3 ? 50 : 0), c[1] * (1 - k) + 79 * k + (h > -3 ? 50 : 0), c[2] * (1 - k) + 108 * k + (h > -3 ? 30 : 0)]; }
  if (t === 'cliff' && STYLE[style[i]] !== 'greek_cycladic') c = hex('#B3AA98');
  if (vegetation[i]) c = hex(VC[VEGETATION[vegetation[i]]]);
  if (road[i]) c = hex('#D8CDB8');
  // hillshade
  if (t !== 'sea') {
    const hx = heights[y * W + Math.min(W - 1, x + 1)] - heights[y * W + Math.max(0, x - 1)];
    const hy = heights[Math.min(H - 1, y + 1) * W + x] - heights[Math.max(0, y - 1) * W + x];
    const sh = Math.max(0.55, Math.min(1.25, 1 - (hx + hy) * 0.08));
    c = c.map((v) => v * sh);
  }
  c = c.map((v) => Math.max(0, Math.min(255, v)));
  for (let sy = 0; sy < S; sy++) for (let sx = 0; sx < S; sx++) { const o = ((y * S + sy) * PW + x * S + sx) * 3; px[o] = c[0]; px[o + 1] = c[1]; px[o + 2] = c[2]; }
}
for (const p of plots) {
  const c = hex(SC[p.style]);
  for (let y = p.rect.y * S; y < (p.rect.y + p.rect.h) * S; y++) for (let x = p.rect.x * S; x < (p.rect.x + p.rect.w) * S; x++) {
    const edge = y === p.rect.y * S || x === p.rect.x * S || y === (p.rect.y + p.rect.h) * S - 1 || x === (p.rect.x + p.rect.w) * S - 1;
    const o = (y * PW + x) * 3; const cc = edge ? [60, 40, 30] : c; px[o] = cc[0]; px[o + 1] = cc[1]; px[o + 2] = cc[2];
  }
}
// Each nation's ensign: a ring in its colour round its cluster, a dot on its harbour.
for (const q of world.nations ?? []) {
  const c = hex(q.colour);
  for (let a = 0; a < 2 * Math.PI; a += 0.5 / q.radius) for (let t = 0; t < 3; t++) {
    const x = Math.round((q.centre.x + Math.cos(a) * (q.radius + t)) * S), y = Math.round((q.centre.y + Math.sin(a) * (q.radius + t)) * S);
    if (x < 0 || y < 0 || x >= PW || y >= PH) continue;
    const o = (y * PW + x) * 3; px[o] = c[0]; px[o + 1] = c[1]; px[o + 2] = c[2];
  }
  if (q.harbor) for (let dy = -6; dy <= 6; dy++) for (let dx = -6; dx <= 6; dx++) {
    if (dx * dx + dy * dy > 36) continue;
    const x = (q.harbor.x + dx) * S, y = (q.harbor.y + dy) * S;
    if (x < 0 || y < 0 || x >= PW || y >= PH) continue;
    const o = (y * PW + x) * 3; px[o] = c[0]; px[o + 1] = c[1]; px[o + 2] = c[2];
  }
}
writePNG(`${out}/island-preview.png`, PW, PH, px);

function writePNG(path, w, h, rgb) {
  const raw = Buffer.alloc((w * 3 + 1) * h);
  for (let y = 0; y < h; y++) { raw[y * (w * 3 + 1)] = 0; Buffer.from(rgb.buffer, y * w * 3, w * 3).copy(raw, y * (w * 3 + 1) + 1); }
  const crcT = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
  const crc = (b) => { let c = 0xffffffff; for (const v of b) c = crcT[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (type, data) => { const len = Buffer.alloc(4); len.writeUInt32BE(data.length); const td = Buffer.concat([Buffer.from(type), data]); const cr = Buffer.alloc(4); cr.writeUInt32BE(crc(td)); return Buffer.concat([len, td, cr]); };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 2;
  writeFileSync(path, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
}
