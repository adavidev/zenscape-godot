// A world map of rival island nations: several island clusters (each a big
// island with islets round it, made by generateIsland's archipelago), spaced
// out over open sea on one grid, each cluster a nation in one of two blocs.
//
//   import { generateWorld } from './worldgen.js'
//   const world = generateWorld({ seed: 7, nations: 4 })
//
// The result has generateIsland's shape (heights, terrain, plots, villages,
// harbor ...) so toContractJSON writes it as an island.json, plus `nations`:
// [{ id, name, bloc, colour, centre {x, y} cells, radius cells, size, layout,
//    harbor {x, y} | null, villages [i] (into world.villages) }].
// Nation 0 is the player's; world.harbor is its harbour.
import { generateIsland, STYLE } from './islandgen.js';

// Period names (about 1900), none of them a real state: a nation is named for
// its main island's look.
const NAMES = ['Aurelia', 'Calvera', 'Montebrisa', 'Thessara', 'Varona', 'Lissandra', 'Korvos', 'Ostrava Minor', 'Peloria', 'San Teodoro'];
// Ensign colours (muted, the walker paint lifts them).
const COLOURS = ['#2F5D8A', '#A8442E', '#C9A227', '#3E7A4F', '#6B4C8A', '#B86B2E'];
// Each nation's islands: a big one with islets (satellites) mostly, now and
// then two across a strait.
const LAYOUTS = ['satellites', 'satellites', 'satellites', 'twins'];

function mulberry32(a) {
  return function () {
    a |= 0; a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export function generateWorld(opts = {}) {
  const t0 = Date.now();
  const seed = opts.seed ?? 7;
  const W = opts.width ?? 1280, H = opts.height ?? W;
  const count = Math.max(2, Math.min(6, opts.nations ?? 4));
  const rand = mulberry32(seed ^ 0x51ed270b);
  // Tile sizes (cells): the player's and one rival big, the rest smaller.
  const sizes = [];
  for (let k = 0; k < count; k++) sizes.push(k < 2 ? 448 + ((rand() * 2) | 0) * 32 : 320 + ((rand() * 3) | 0) * 32);
  // Spread the tiles over the world, the open sea between: a tile may lap a
  // neighbour's margin (its islands keep off their own tile's edge) but the
  // clusters keep a strait of `gap` cells between them.
  const gap = opts.gap ?? 70;
  const tiles = [];
  for (let k = 0; k < count; k++) {
    const s = sizes[k];
    let best = null, bestScore = -Infinity;
    for (let t = 0; t < 600; t++) {
      const x = Math.round(rand() * (W - s)), y = Math.round(rand() * (H - s));
      const cx = x + s / 2, cy = y + s / 2;
      // Islands reach to about 0.42 of a tile from its centre.
      let worst = Infinity;
      for (const o of tiles) worst = Math.min(worst, Math.hypot(cx - o.cx, cy - o.cy) - 0.42 * (s + o.s));
      if (tiles.length && worst < gap) continue;
      // Prefer spread: the farthest from the others, a little random.
      const score = (tiles.length ? worst : 0) + rand() * 40;
      if (score > bestScore) { bestScore = score; best = { x, y, s, cx, cy }; }
    }
    if (!best) {
      // Crowded: shrink this tile and try again.
      if (sizes[k] > 256) { sizes[k] -= 32; k--; continue; }
      break;
    }
    tiles.push(best);
  }

  const n = W * H;
  const heights = new Float32Array(n).fill(-40);
  const slope = new Float32Array(n);
  const terrain = new Uint8Array(n);   // 0 = sea
  const vegetation = new Uint8Array(n);
  const style = new Uint8Array(n);
  const road = new Uint8Array(n);
  const terraceLevel = new Int16Array(n).fill(-1);
  const owner = new Int8Array(n).fill(-1);
  const plots = [], villages = [], nations = [];
  const names = NAMES.slice();
  for (let i = names.length - 1; i > 0; i--) { const j = (rand() * (i + 1)) | 0; [names[i], names[j]] = [names[j], names[i]]; }
  // Two blocs: the player's (0) and the rivals' (1); with four or more nations
  // each bloc has more than one, so allies stand together.
  const blocOf = (k) => (k === 0 ? 0 : count <= 2 ? 1 : k % 2 === 1 ? 1 : (k === count - 1 && count % 2 === 1 ? 1 : 0));
  tiles.forEach((t, k) => {
    const layout = LAYOUTS[(rand() * LAYOUTS.length) | 0];
    const isle = generateIsland({ seed: (seed * 7919 + k * 104729) >>> 0, shape: 'archipelago', layout: k === 0 ? 'satellites' : layout, width: t.s, height: t.s });
    const S = t.s;
    // Paste where this tile's ground is higher than what is there (sea floor
    // meets sea floor, land wins).
    for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) {
      const wx = t.x + x, wy = t.y + y;
      if (wx < 0 || wy < 0 || wx >= W || wy >= H) continue;
      const i = y * S + x, j = wy * W + wx, h = isle.heights[i];
      if (h <= heights[j]) continue;
      heights[j] = h; slope[j] = isle.slope[i]; terrain[j] = isle.terrain[i]; vegetation[j] = isle.vegetation[i];
      style[j] = isle.style[i]; road[j] = isle.road[i]; terraceLevel[j] = isle.terraceLevel[i];
      owner[j] = h > 0 ? k : owner[j];
    }
    const v0 = villages.length;
    for (const v of isle.villages) villages.push({ x: v.x + t.x, y: v.y + t.y, style: v.style, nation: k });
    for (const p of isle.plots) {
      plots.push({ ...p, id: plots.length, nation: k, rect: { ...p.rect, x: p.rect.x + t.x, y: p.rect.y + t.y }, roadCell: { x: p.roadCell.x + t.x, y: p.roadCell.y + t.y } });
    }
    const hc = isle.harbor ? { x: isle.harbor.center.x + t.x, y: isle.harbor.center.y + t.y } : null;
    let land = 0;
    for (let i = 0; i < S * S; i++) if (isle.heights[i] > 0) land++;
    nations.push({
      id: k, name: names[k % names.length], bloc: blocOf(k), colour: COLOURS[k % COLOURS.length],
      centre: { x: Math.round(t.cx), y: Math.round(t.cy) }, radius: Math.round(t.s * 0.45), tile: { x: t.x, y: t.y, size: t.s },
      layout: isle.layout, isles: isle.isles, landCells: land, harbor: hc,
      villages: Array.from({ length: villages.length - v0 }, (_, q) => v0 + q),
    });
  });
  // The pasted plots' cells may have lost to a neighbour's land; drop those.
  const kept = plots.filter((p) => {
    for (let y = p.rect.y; y < p.rect.y + p.rect.h; y++) for (let x = p.rect.x; x < p.rect.x + p.rect.w; x++) {
      if (x < 0 || y < 0 || x >= W || y >= H || owner[y * W + x] !== p.nation) return false;
    }
    return true;
  });
  kept.forEach((p, i) => { p.id = i; });

  const world = {
    version: 0, seed, shape: 'world', layout: `${count} nations`, isles: nations.reduce((a, b) => a + b.isles, 0),
    width: W, height: H, cellSize: 3, seaLevel: 0, peak: heights.reduce((a, b) => Math.max(a, b), 0),
    heights, slope, terrain, vegetation, style, road, terraceLevel, plots: kept,
    harbor: nations[0].harbor ? { cells: 1, center: nations[0].harbor } : null,
    villages, nations,
    stats: {},
  };
  const t = {};
  for (let i = 0; i < n; i++) t[terrain[i]] = (t[terrain[i]] || 0) + 1;
  world.stats = {
    generationMs: Date.now() - t0, nations: nations.map((q) => `${q.name} (bloc ${q.bloc}, ${q.layout}, ${q.isles} isles, ${q.villages.length} villages)`),
    plots: kept.length, landCells: n - (t[0] || 0),
  };
  return world;
}

export { STYLE };
