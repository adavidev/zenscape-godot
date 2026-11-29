// A JavaScript port of the island town's buildings (scripts/island_town/
// town_wfc.gd, med_architecture.gd, med_dresser.gd, med_kit.gd tint, and the
// plot loop of studies/island_town_on_island.gd), so the web preview can
// dress any generated island, not only the four the engine exported.
// Same passes, tables and weights; its random draws are its own (mulberry32,
// not Godot's PCG), so a plot gets a building of the same kind as in the
// engine, not the very same one. Keep in step with the GDScript.

// ---- seeded random ---------------------------------------------------------
function _mb32(a) {
  return function () {
    a |= 0; a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
function _hash(...parts) {
  let h = 2166136261 >>> 0;
  for (const p of parts) {
    const s = String(p) + '\u0001';
    for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619) >>> 0; }
  }
  return h;
}
function _rng(...parts) {
  const f = _mb32(_hash(...parts));
  return { randf: f, randi: () => (f() * 4294967296) >>> 0 };
}

// ---- the solver (town_wfc.gd) ---------------------------------------------
function _count(m) { let c = 0; while (m) { m &= m - 1; c++; } return c; }
function _first(m) { if (!m) return -1; let i = 0; while (!(m & 1)) { m >>>= 1; i++; } return i; }

function wfcSolve(options, domains0, weights, edges, relations, seed, tries = 6) {
  const n = domains0.length, domains = Int32Array.from(domains0);
  for (let i = 0; i < n; i++) for (let o = 0; o < options; o++) if (weights[i][o] <= 0) domains[i] &= ~(1 << o);
  const adj = Array.from({ length: n }, () => []);
  for (const [a, b, r] of edges) { adj[a].push(b, r, 1); adj[b].push(a, r, 0); }
  const back = relations.map((table) => {
    const t = new Int32Array(options);
    for (let i = 0; i < options; i++) for (let j = 0; j < options; j++) if (table[i] & (1 << j)) t[j] |= 1 << i;
    return t;
  });
  const propagate = (dom, queue) => {
    for (let head = 0; head < queue.length; head++) {
      const a = queue[head], links = adj[a];
      for (let k = 0; k < links.length; k += 3) {
        const b = links[k], table = links[k + 2] === 1 ? relations[links[k + 1]] : back[links[k + 1]];
        let allowed = 0, m = dom[a];
        for (let i = 0; m !== 0 && i < options; i++, m >>>= 1) if (m & 1) allowed |= table[i];
        const trimmed = dom[b] & allowed;
        if (trimmed !== dom[b]) { if (trimmed === 0) return false; dom[b] = trimmed; queue.push(b); }
      }
    }
    return true;
  };
  const draw = (mask, w, rng) => {
    let total = 0;
    for (let i = 0; i < options; i++) if (mask & (1 << i)) total += Math.max(w[i], 0.0001);
    let at = rng.randf() * total, last = -1;
    for (let i = 0; i < options; i++) if (mask & (1 << i)) { last = i; at -= Math.max(w[i], 0.0001); if (at <= 0) return i; }
    return last;
  };
  let picks = 0;
  for (let attempt = 0; attempt < tries; attempt++) {
    const rng = _rng(seed, attempt), dom = Int32Array.from(domains);
    let ok = true;
    for (let i = 0; i < n; i++) if (dom[i] === 0) ok = false;
    if (ok) ok = propagate(dom, Array.from({ length: n }, (_, i) => i));
    while (ok) {
      let best = -1, bestCount = 99, bestTie = 0;
      for (let i = 0; i < n; i++) {
        const c = _count(dom[i]);
        if (c <= 1) continue;
        const tie = rng.randf();
        if (c < bestCount || (c === bestCount && tie < bestTie)) { best = i; bestCount = c; bestTie = tie; }
      }
      if (best < 0) break;
      dom[best] = 1 << draw(dom[best], weights[best], rng);
      picks++;
      ok = propagate(dom, [best]);
    }
    if (ok) return { ok: true, choice: Array.from(dom, _first), tries: attempt + 1, picks };
  }
  return { ok: false, choice: new Array(n).fill(-1), tries, picks };
}

// ---- the passes (med_architecture.gd) -------------------------------------
const TYPES = ['house', 'workshop', 'farmhouse', 'chapel', 'harbor_shed', 'market'];
const STYLES = ['greek_cycladic', 'italian_amalfi', 'italian_ligurian', 'hydra_stone', 'dalmatian_stone'];
const STOREY = 3.2, CELL = 4.0, MAX_LEVEL = 4, STEP_BIAS = 0.35, PLINTH_SINK = 0.3;
const DIRS = [[0, 1], [1, 0], [0, -1], [-1, 0]];
const EDGE_NAMES = ['S', 'E', 'N', 'W'];
const F = { BLANK: 0, WINDOW: 1, WINDOW_PAIR: 2, DOOR: 3, ARCH_WINDOW: 4, LOGGIA: 5, BALCONY: 6, NICHE: 7, BOAT_ARCH: 8 }, NF = 9;
const FACE_IDS = ['wall_blank', 'wall_window', 'wall_window_pair', 'wall_door', 'wall_arch_window', 'wall_loggia', 'wall_balcony', 'wall_niche', 'wall_boat_arch'];
const R = { TERRACE: 0, FLAT: 1, VAULT_X: 2, VAULT_Y: 3, DOME: 4, PERGOLA: 5, CHIMNEY: 6, PITCHED_X: 7, PITCHED_Y: 8 }, NR = 9;
const ROOF_IDS = ['roof_terrace', 'roof_flat', 'roof_vault', 'roof_vault', 'roof_dome', 'roof_pergola', 'roof_chimney', 'roof_pitched', 'roof_pitched'];
const FACE_WEIGHTS = {
  greek_cycladic: [3.0, 2.2, 0.6, 0.0, 0.5, 0.25, 0.1, 0.5, 0.0],
  italian_amalfi: [1.6, 2.0, 1.0, 0.0, 0.8, 0.5, 1.2, 0.2, 0.0],
  italian_ligurian: [0.8, 3.0, 1.2, 0.0, 0.3, 0.1, 0.8, 0.1, 0.0],
  hydra_stone: [1.4, 2.6, 0.8, 0.0, 0.5, 0.15, 0.4, 0.1, 0.0],
  dalmatian_stone: [1.2, 2.6, 0.9, 0.0, 0.9, 0.25, 0.5, 0.1, 0.0],
};
const ROOF_WEIGHTS = {
  greek_cycladic: [3.0, 1.0, 0.25, 0.25, 0.0, 0.5, 0.4, 0.0, 0.0],
  italian_amalfi: [1.6, 0.4, 1.4, 1.4, 0.0, 1.0, 0.3, 0.15, 0.15],
  italian_ligurian: [0.5, 0.1, 0.1, 0.1, 0.0, 0.4, 0.2, 3.0, 3.0],
  hydra_stone: [0.4, 0.1, 0.0, 0.0, 0.0, 0.2, 0.3, 3.0, 3.0],
  dalmatian_stone: [0.3, 0.1, 0.0, 0.0, 0.0, 0.2, 0.3, 3.0, 3.0],
};
const AIR = 0, ROOM = 1, EARTH = 2;
const Y = { PAVE: 0, WELL: 1, CISTERN: 2, OVEN: 3, LAUNDRY: 4, COOP: 5, VEG: 6, OLIVE: 7, VINE: 8, BENCH: 9, SHED: 10, POTS: 11, NETS: 12, CITRUS: 13, GARDEN: 14 }, NY = 15;
const YARD_IDS = ['court', 'yard_well', 'yard_cistern', 'yard_oven', 'yard_laundry', 'yard_coop', 'yard_veg', 'yard_olive',
  'yard_vine', 'yard_bench', 'yard_shed', 'yard_pots', 'yard_nets', 'yard_citrus', 'garden'];
const YARD_WEIGHTS = {
  house:       [0.7, 0.3, 0.4, 0.3, 1.2, 0.2, 0.3, 0.4, 1.1, 0.7, 0.2, 1.0, 0.0, 0.3, 0.0],
  farmhouse:   [0.3, 0.7, 0.5, 0.8, 0.8, 1.2, 1.4, 1.0, 1.0, 0.2, 0.6, 0.3, 0.0, 0.4, 0.0],
  workshop:    [1.4, 0.3, 0.3, 0.3, 0.2, 0.0, 0.0, 0.2, 0.3, 0.3, 1.2, 0.5, 0.0, 0.0, 0.0],
  harbor_shed: [1.0, 0.0, 0.2, 0.0, 0.2, 0.0, 0.0, 0.0, 0.1, 0.3, 0.6, 0.3, 1.6, 0.0, 0.0],
  chapel:      [2.0, 0.3, 0.6, 0.0, 0.0, 0.0, 0.0, 0.8, 0.3, 0.6, 0.0, 0.6, 0.0, 0.2, 0.0],
  market:      [2.0, 0.4, 0.2, 0.2, 0.0, 0.0, 0.0, 0.3, 1.0, 0.8, 0.2, 0.8, 0.0, 0.2, 0.0],
};
const B = { OPEN: 0, WALL: 1, GATE: 2, DRYSTONE: 3, FENCE: 4, HEDGE: 5, RAIL: 6, BRICK: 7 }, NB = 8;
const BOUND_IDS = ['', 'court_wall', 'court_gate', 'edge_drystone', 'edge_fence', 'edge_hedge', 'edge_rail', 'edge_brick'];
const BOUND_STYLE = {
  greek_cycladic:   [1.0, 2.0, 1.0, 1.2, 0.6, 0.6, 0.5, 0.3],
  italian_amalfi:   [1.0, 1.0, 1.0, 0.6, 0.9, 1.0, 2.0, 1.4],
  italian_ligurian: [1.0, 0.8, 1.0, 0.9, 1.3, 1.0, 1.5, 1.4],
  hydra_stone:      [1.0, 1.0, 1.0, 2.0, 0.7, 0.6, 1.0, 0.6],
  dalmatian_stone:  [1.0, 1.0, 1.0, 2.2, 0.4, 0.5, 0.8, 0.2],
};
const VINE_CHANCE = { greek_cycladic: 0.25, italian_amalfi: 0.4, italian_ligurian: 0.35, hydra_stone: 0.25, dalmatian_stone: 0.3 };

const _mask = (list) => list.reduce((m, i) => m | (1 << i), 0);
const _ban = (t, a, b) => { t[a] &= ~(1 << b); };
const TABLES = (() => {
  const fl = new Int32Array(NF).fill((1 << NF) - 1), fv = new Int32Array(NF).fill((1 << NF) - 1);
  _ban(fl, F.DOOR, F.DOOR); _ban(fl, F.WINDOW_PAIR, F.WINDOW_PAIR);
  for (const f of [F.WINDOW, F.WINDOW_PAIR, F.DOOR, F.BALCONY, F.BOAT_ARCH]) { _ban(fl, F.LOGGIA, f); _ban(fl, f, F.LOGGIA); }
  for (let below = 0; below < NF; below++) {
    if (![F.LOGGIA, F.BLANK, F.ARCH_WINDOW, F.NICHE].includes(below)) _ban(fv, below, F.LOGGIA);
    _ban(fv, below, F.BOAT_ARCH);
  }
  fv[F.LOGGIA] = _mask([F.LOGGIA, F.BLANK, F.WINDOW, F.BALCONY, F.ARCH_WINDOW]);
  fv[F.BOAT_ARCH] = _mask([F.BLANK, F.WINDOW, F.NICHE]);
  _ban(fv, F.DOOR, F.DOOR);
  const re = new Int32Array(NR).fill((1 << NR) - 1), rs = Int32Array.from(re);
  for (const t of [re, rs]) {
    _ban(t, R.VAULT_X, R.VAULT_Y); _ban(t, R.VAULT_Y, R.VAULT_X);
    _ban(t, R.PITCHED_X, R.PITCHED_Y); _ban(t, R.PITCHED_Y, R.PITCHED_X);
    for (const v of [R.VAULT_X, R.VAULT_Y]) { _ban(t, R.PITCHED_X, v); _ban(t, v, R.PITCHED_X); _ban(t, R.PITCHED_Y, v); _ban(t, v, R.PITCHED_Y); }
    _ban(t, R.DOME, R.DOME); _ban(t, R.CHIMNEY, R.CHIMNEY);
  }
  const yn = new Int32Array(NY).fill((1 << NY) - 1);
  for (const k of [Y.WELL, Y.CISTERN, Y.OVEN, Y.COOP, Y.SHED, Y.BENCH, Y.NETS, Y.LAUNDRY]) _ban(yn, k, k);
  _ban(yn, Y.WELL, Y.CISTERN); _ban(yn, Y.CISTERN, Y.WELL);
  const bn = new Int32Array(NB);
  for (let k = 0; k < NB; k++) bn[k] = _mask([k, B.OPEN, B.GATE]);
  bn[B.OPEN] = (1 << NB) - 1; bn[B.GATE] = (1 << NB) - 1;
  for (const [a, c] of [[B.WALL, B.RAIL], [B.HEDGE, B.FENCE], [B.HEDGE, B.DRYSTONE], [B.BRICK, B.WALL], [B.BRICK, B.RAIL]]) { bn[a] |= 1 << c; bn[c] |= 1 << a; }
  return { faceLateral: fl, faceVertical: fv, roofEast: re, roofSouth: rs, yardNext: yn, boundNext: bn };
})();

class Site {
  constructor(p, kind) {
    this.plot = p;
    this.type = TYPES.includes(kind) ? kind : 'house';
    this.style = STYLES.includes(p.style) ? p.style : 'greek_cycladic';
    const rect = p.rect || { x: 0, y: 0, w: 2, h: 2 };
    this.w = Math.max(1, Math.min(12, rect.w | 0)); this.h = Math.max(1, Math.min(12, rect.h | 0));
    this.cell = p.cellSize ?? CELL;
    this.rng = _rng(p.seed | 0, p.id ?? '', this.type);
    const rc = p.roadCell || {};
    this.road = [(rc.x ?? rect.x) - rect.x, (rc.y ?? rect.y) - rect.y];
    const hi = p.edgeHints || {};
    this.hints = EDGE_NAMES.map((e) => hi[e] ?? 'open');
    this.entrance = Math.max(0, EDGE_NAMES.indexOf(p.entranceEdge ?? 'S'));
    this.links = [];
    for (const e of p.links || []) { const k = EDGE_NAMES.indexOf(e); if (k >= 0 && !this.links.includes(k)) this.links.push(k); }
    this.faceSlots = []; this.roofSlots = []; this.door = [-1, -1, 0, 0]; this.modules = []; this.downhill = 0; this.stairCell = [-1, -1]; this.stepped = new Set(); this.towerCell = [-1, -1];
    this.ground_();
  }
  ground_() {
    const { w, h } = this, n = w * h, base = this.plot.baseHeight ?? 0, hs = this.plot.heights || [];
    this.ground = new Float64Array(n);
    for (let i = 0; i < n; i++) this.ground[i] = i < hs.length ? hs[i] : base;
    this.origin = Infinity;
    for (const g of this.ground) this.origin = Math.min(this.origin, g);
    this.step = new Int32Array(n);
    for (let i = 0; i < n; i++) this.step[i] = Math.max(0, Math.min(MAX_LEVEL - 1, Math.floor((this.ground[i] - this.origin) / STOREY + STEP_BIAS)));
    for (let pass = 0; pass < 2; pass++) for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) for (let d = 0; d < 4; d++) {
      const nx = x + DIRS[d][0], ny = y + DIRS[d][1];
      if (this.inside(nx, ny) && this.step[this.at(x, y)] > this.step[this.at(nx, ny)] + 1) this.step[this.at(x, y)] = this.step[this.at(nx, ny)] + 1;
    }
    let fx = 0, fy = 0;
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      const g = this.ground[this.at(x, y)] - this.origin;
      fx -= (x - (w - 1) * 0.5) * g; fy -= (y - (h - 1) * 0.5) * g;
    }
    const fl = Math.hypot(fx, fy);
    if (fl > 0.2 * this.cell) {
      let best = -1;
      for (let d = 0; d < 4; d++) { const dot = (fx * DIRS[d][0] + fy * DIRS[d][1]) / fl; if (dot > best) { best = dot; this.downhill = d; } }
    } else {
      this.downhill = (this.entrance + 2) % 4;
      for (let d = 0; d < 4; d++) if (this.hints[d] === 'sea' || this.hints[d] === 'cliff') this.downhill = d;
    }
    this.top = new Int32Array(n); this.room = new Uint8Array(n); this.court = new Uint8Array(n);
    this.garden = new Uint8Array(n); this.walk = new Uint8Array(n);
  }
  at(x, y) { return y * this.w + x; }
  inside(x, y) { return x >= 0 && y >= 0 && x < this.w && y < this.h; }
  fill(cx, cy, level) {
    const i = this.at(Math.max(0, Math.min(this.w - 1, cx)), Math.max(0, Math.min(this.h - 1, cy)));
    if (level < this.step[i]) return EARTH;
    if (this.inside(cx, cy) && this.room[i] === 1 && level < this.top[i]) return ROOM;
    return AIR;
  }
  edgeOf(x, y, d) { return this.inside(x + DIRS[d][0], y + DIRS[d][1]) ? -1 : d; }
  add(id, x, y, level, rotation, extra) { this.modules.push(Object.assign({ moduleId: id, x, y, level, rotation }, extra)); }
}

function _massing(b) {
  const r = b.rng;
  let most = [4, 4];
  if (b.type === 'chapel') most = b.entrance % 2 === 0 ? [1, 2] : [2, 1];
  else if (b.type === 'workshop' || b.type === 'harbor_shed') most = b.w >= b.h ? [3, 2] : [2, 3];
  else if (b.type === 'market' || b.type === 'farmhouse') most = [3, 3];
  const size = [Math.min(b.w, most[0]), Math.min(b.h, most[1])], spare = [b.w - size[0], b.h - size[1]];
  const lo = [Math.trunc(spare[0] / 2), Math.trunc(spare[1] / 2)];
  if (spare[0] > 0 && b.entrance === 1) lo[0] = 0;
  if (spare[0] > 0 && b.entrance === 3) lo[0] = spare[0];
  if (spare[1] > 0 && b.entrance === 0) lo[1] = 0;
  if (spare[1] > 0 && b.entrance === 2) lo[1] = spare[1];
  const hi = [lo[0] + size[0], lo[1] + size[1]];
  // A front yard: a home three rooms deep may keep its entrance row as a yard.
  const deep = b.entrance % 2 === 0 ? size[1] : size[0];
  const keep = b.type === 'house' ? (b.style === 'italian_ligurian' ? 0.25 : 0.4) : b.type === 'farmhouse' ? 0.6 : 0;
  if (deep >= 3 && r.randf() < keep) {
    if (b.entrance === 0) hi[1]--; else if (b.entrance === 1) hi[0]--; else if (b.entrance === 2) lo[1]++; else lo[0]++;
    size[0] = hi[0] - lo[0]; size[1] = hi[1] - lo[1];
  }
  let storeys = 1;
  if (b.type === 'house') storeys = r.randf() < (b.style === 'greek_cycladic' ? 0.6 : 0.85) ? 2 : 1;
  else if (b.type === 'farmhouse') storeys = r.randf() < 0.4 ? 2 : 1;
  if (b.type === 'house' && b.style === 'italian_amalfi' && size[0] * size[1] >= 4 && r.randf() < 0.35) storeys = 3;
  if (b.type === 'house' && b.style === 'italian_ligurian') storeys = r.randf() < 0.75 ? 3 : 4;
  if (b.type === 'house' && b.style === 'hydra_stone') storeys = 2;
  if (b.type === 'house' && b.style === 'dalmatian_stone') storeys = r.randf() < 0.5 ? 3 : 2;
  for (let y = lo[1]; y < hi[1]; y++) for (let x = lo[0]; x < hi[0]; x++) {
    const i = b.at(x, y); b.room[i] = 1; b.top[i] = Math.min(b.step[i] + storeys, MAX_LEVEL);
  }
  if (storeys >= 2 && (b.style === 'greek_cycladic' || b.style === 'italian_amalfi')) {
    const d = b.downhill, row = []; let rest = 0;
    for (let y = lo[1]; y < hi[1]; y++) for (let x = lo[0]; x < hi[0]; x++) {
      const nx = x + DIRS[d][0], ny = y + DIRS[d][1];
      if (nx < lo[0] || ny < lo[1] || nx >= hi[0] || ny >= hi[1]) row.push([x, y]); else rest++;
    }
    if (rest > 0) for (const [x, y] of row) b.top[b.at(x, y)] -= 1;
    if (storeys === 3 && b.style === 'italian_amalfi')
      for (let y = lo[1]; y < hi[1]; y++) for (let x = lo[0]; x < hi[0]; x++) {
        const i = b.at(x, y); if (b.top[i] - b.step[i] === 3 && r.randf() < 0.5) b.top[i] -= 1;
      }
  }
}

function _carve(b) {
  const r = b.rng;
  let rooms = 0;
  for (let i = 0; i < b.w * b.h; i++) rooms += b.room[i];
  const homes = b.type === 'house' || b.type === 'farmhouse';
  const lo = [b.w, b.h], hi = [-1, -1];
  for (let y = 0; y < b.h; y++) for (let x = 0; x < b.w; x++) if (b.room[b.at(x, y)] === 1) {
    lo[0] = Math.min(lo[0], x); lo[1] = Math.min(lo[1], y); hi[0] = Math.max(hi[0], x); hi[1] = Math.max(hi[1], y);
  }
  const size = [hi[0] - lo[0] + 1, hi[1] - lo[1] + 1];
  let carved = false;
  const across = b.downhill % 2 === 0 ? 0 : 1, width = across === 0 ? size[0] : size[1];
  if (homes && rooms === b.w * b.h && width >= 3 && r.randf() < 0.45) {
    const side = r.randf() < 0.5 ? (b.downhill + 1) % 4 : (b.downhill + 3) % 4;
    for (let y = lo[1]; y <= hi[1]; y++) for (let x = lo[0]; x <= hi[0]; x++) {
      if (!b.inside(x + DIRS[side][0], y + DIRS[side][1])) {
        const i = b.at(x, y); b.room[i] = 0; b.top[i] = 0; b.walk[i] = 1; rooms--;
      }
    }
    carved = true;
  }
  if (homes && size[0] >= 3 && size[1] >= 3 && rooms >= 8 && r.randf() < (b.style === 'greek_cycladic' ? 0.4 : 0.65)) {
    const mx = lo[0] + Math.trunc(size[0] / 2), my = lo[1] + Math.trunc(size[1] / 2), i = b.at(mx, my);
    if (b.room[i] === 1) { b.room[i] = 0; b.top[i] = 0; b.garden[i] = 1; rooms--; carved = true; }
  }
  if (homes && !carved && rooms >= 4 && rooms === b.w * b.h) {
    const d = b.entrance, row = [];
    for (let y = 0; y < b.h; y++) for (let x = 0; x < b.w; x++) if (!b.inside(x + DIRS[d][0], y + DIRS[d][1])) row.push([x, y]);
    const dist = (c) => Math.hypot(c[0] - b.road[0], c[1] - b.road[1]);
    row.sort((a, c) => dist(c) - dist(a));
    const corner = row[0], cut = [corner];
    if (b.type === 'farmhouse' && row.length > 2) cut.push(row[1]);
    const behind = [corner[0] - DIRS[d][0], corner[1] - DIRS[d][1]];
    if (r.randf() < 0.5 && b.inside(behind[0], behind[1]) && rooms >= 6) cut.push(behind);
    const planted = r.randf() < (b.style === 'greek_cycladic' ? 0.35 : 0.6);
    for (const [x, y] of cut) { const i = b.at(x, y); b.room[i] = 0; b.top[i] = 0; if (planted) b.garden[i] = 1; }
  }
  for (let i = 0; i < b.w * b.h; i++) if (b.room[i] === 0) b.court[i] = 1;
}

function _walkable(b, x, y, level) {
  if (b.fill(x, y, level) !== AIR) return false;
  if (level === 0) return true;
  return b.fill(x, y, level - 1) !== AIR;
}

function _facade(b) {
  const index = new Map(), key = (x, y, l, d) => `${x},${y},${l},${d}`;
  for (let y = 0; y < b.h; y++) for (let x = 0; x < b.w; x++) {
    const i = b.at(x, y);
    if (b.room[i] === 0) continue;
    for (let level = b.step[i]; level < b.top[i]; level++) for (let d = 0; d < 4; d++) {
      if (b.fill(x + DIRS[d][0], y + DIRS[d][1], level) !== AIR) continue;
      index.set(key(x, y, level, d), b.faceSlots.length); b.faceSlots.push([x, y, level, d]);
    }
  }
  const n = b.faceSlots.length, domains = new Int32Array(n), weights = [], base = FACE_WEIGHTS[b.style];
  let doorSlot = -1, best = Infinity;
  for (let s = 0; s < n; s++) {
    const [x, y, l, d] = b.faceSlots[s];
    if (d !== b.entrance || !_walkable(b, x + DIRS[d][0], y + DIRS[d][1], l)) continue;
    const dist = Math.hypot(x - b.road[0], y - b.road[1]) + l * 0.01;
    if (dist < best) { best = dist; doorSlot = s; }
  }
  if (doorSlot < 0) for (let s = 0; s < n; s++) {
    const [x, y, l, d] = b.faceSlots[s];
    if (_walkable(b, x + DIRS[d][0], y + DIRS[d][1], l)) { doorSlot = s; break; }
  }
  for (let s = 0; s < n; s++) {
    const [x, y, level, d] = b.faceSlots[s];
    let w = base.slice();
    const walk = _walkable(b, x + DIRS[d][0], y + DIRS[d][1], level), edge = b.edgeOf(x, y, d);
    const hint = edge >= 0 ? b.hints[edge] : 'court', groundFloor = level === b.step[b.at(x, y)];
    if (hint === 'plot') w = [1, 0, 0, 0, 0, 0, 0, 0, 0];
    else {
      if (hint === 'sea' || hint === 'cliff' || d === b.downhill) { w[F.LOGGIA] *= 3; w[F.ARCH_WINDOW] *= 2; w[F.BALCONY] *= 2; }
      if (hint === 'road') w[F.LOGGIA] *= 0.3;
      if (d === (b.downhill + 2) % 4) { w[F.BLANK] *= 2.5; w[F.WINDOW_PAIR] *= 0.3; w[F.LOGGIA] = 0; w[F.BALCONY] *= 0.2; }
      else if (d === b.downhill) { w[F.WINDOW_PAIR] *= 1.6; w[F.BLANK] *= 0.5; }
      if (walk) { w[F.BALCONY] = 0; w[F.DOOR] = d === b.entrance ? 0 : 0.2; }
      else { w[F.DOOR] = 0; if (groundFloor) w[F.BALCONY] = 0; }
      if (!groundFloor) w[F.NICHE] *= 0.3;
    }
    if (b.type === 'chapel') w = [4, 0, 0, 0, 0.6, 0, 0, 0.8, 0];
    else if (b.type === 'workshop') { w[F.ARCH_WINDOW] *= 3; w[F.BALCONY] = 0; if (walk) w[F.DOOR] = 0.4; }
    else if (b.type === 'market') { w[F.BALCONY] = 0; if (groundFloor && (hint === 'road' || d === b.entrance || hint === 'open')) w[F.LOGGIA] = 8; }
    else if (b.type === 'harbor_shed') { w = [2, 0.4, 0, 0, 0.8, 0, 0, 0, 0]; if (groundFloor && (hint === 'sea' || d === b.downhill)) w[F.BOAT_ARCH] = 6; }
    if (s === doorSlot) {
      w = [0, 0, 0, 1, 0, 0, 0, 0, 0];
      if (b.type === 'harbor_shed' && (hint === 'sea' || d === b.downhill)) w = [0, 0, 0, 0, 0, 0, 0, 0, 1];
    }
    domains[s] = (1 << NF) - 1; weights.push(w);
  }
  const edges = [];
  for (let s = 0; s < n; s++) {
    const [x, y, l, d] = b.faceSlots[s], al = DIRS[(d + 1) % 4];
    const side = index.get(key(x + al[0], y + al[1], l, d)); if (side !== undefined) edges.push([s, side, 0]);
    const up = index.get(key(x, y, l + 1, d)); if (up !== undefined) edges.push([s, up, 1]);
  }
  const solved = wfcSolve(NF, domains, weights, edges, [TABLES.faceLateral, TABLES.faceVertical], b.rng.randi());
  b.faceChoice = solved.choice;
  if (!solved.ok) { b.faceChoice.fill(F.BLANK); if (doorSlot >= 0) b.faceChoice[doorSlot] = F.DOOR; }
  if (doorSlot >= 0) b.door = b.faceSlots[doorSlot].slice();
  for (let s = 0; s < n; s++) { const f = b.faceSlots[s]; b.add(FACE_IDS[b.faceChoice[s]], f[0], f[1], f[2], f[3]); }
  return solved.ok;
}

function _roofs(b) {
  const index = new Map();
  for (let y = 0; y < b.h; y++) for (let x = 0; x < b.w; x++) {
    const i = b.at(x, y); if (b.room[i] === 0) continue;
    index.set(x + ',' + y, b.roofSlots.length); b.roofSlots.push([x, y, b.top[i]]);
  }
  const n = b.roofSlots.length, domains = new Int32Array(n), weights = [], base = ROOF_WEIGHTS[b.style];
  let domeSlot = -1;
  const dalmatian = b.style === 'dalmatian_stone';
  if (b.type === 'chapel' && !dalmatian) {
    let far = -Infinity;
    for (let s = 0; s < n; s++) {
      const k = -(b.roofSlots[s][0] * DIRS[b.entrance][0] + b.roofSlots[s][1] * DIRS[b.entrance][1]);
      if (k > far) { far = k; domeSlot = s; }
    }
  }
  const longX = b.w >= b.h;
  for (let s = 0; s < n; s++) {
    const [x, y, top] = b.roofSlots[s];
    let w = base.slice(), overlooked = false, lowerSide = false;
    for (let d = 0; d < 4; d++) {
      const nx = x + DIRS[d][0], ny = y + DIRS[d][1];
      if (b.fill(nx, ny, top) === ROOM) overlooked = true;
      else if (b.inside(nx, ny) && b.room[b.at(nx, ny)] === 1 && b.top[b.at(nx, ny)] < top) lowerSide = true;
    }
    if (!overlooked) w[R.PERGOLA] *= 0.25; else w[R.TERRACE] *= 1.5;
    if (!overlooked && !lowerSide && top <= 1) w[R.FLAT] *= 1.5;
    if (b.type === 'chapel') w = dalmatian ? [0, 0, 0, 0, 0, 0, 0, longX ? 1 : 0, longX ? 0 : 1] : [0, 0, longX ? 1 : 0, longX ? 0 : 1, 0, 0, 0, 0, 0];
    else if (b.type === 'workshop' || b.type === 'harbor_shed') {
      const pitched = ['italian_ligurian', 'hydra_stone', 'dalmatian_stone'].includes(b.style), along = 3;
      w = [0.3, 0.3, pitched || !longX ? 0 : along, pitched || longX ? 0 : along, 0, 0, b.type === 'workshop' ? 0.2 : 0,
        pitched && longX ? along : 0, pitched && !longX ? along : 0];
    } else if (b.type === 'farmhouse') w[R.CHIMNEY] *= 2;
    if (s === domeSlot) w = [0, 0, 0, 0, 1, 0, 0, 0, 0];
    domains[s] = (1 << NR) - 1; weights.push(w);
  }
  const edges = [];
  for (let s = 0; s < n; s++) {
    const [x, y, top] = b.roofSlots[s];
    const e = index.get((x + 1) + ',' + y); if (e !== undefined && b.roofSlots[e][2] === top) edges.push([s, e, 0]);
    const so = index.get(x + ',' + (y + 1)); if (so !== undefined && b.roofSlots[so][2] === top) edges.push([s, so, 1]);
  }
  const solved = wfcSolve(NR, domains, weights, edges, [TABLES.roofEast, TABLES.roofSouth], b.rng.randi());
  b.roofChoice = solved.choice;
  if (!solved.ok) { b.roofChoice.fill(R.FLAT); if (domeSlot >= 0) b.roofChoice[domeSlot] = R.DOME; }
  for (let s = 0; s < n; s++) {
    const [x, y, top] = b.roofSlots[s], k = b.roofChoice[s];
    b.add(ROOF_IDS[k], x, y, top, k === R.VAULT_Y || k === R.PITCHED_Y ? 1 : 0);
  }
  return solved.ok;
}

const TERRACE_LIKE = [R.TERRACE, R.PERGOLA, R.CHIMNEY];
function _dress(b) {
  for (let s = 0; s < b.roofSlots.length; s++) {
    if (!TERRACE_LIKE.includes(b.roofChoice[s])) continue;
    const [x, y, top] = b.roofSlots[s];
    for (let d = 0; d < 4; d++) if (b.fill(x + DIRS[d][0], y + DIRS[d][1], top) === AIR) b.add('parapet', x, y, top, d);
  }
  if (b.type === 'house' || b.type === 'farmhouse') _stair(b);
  _yard(b);
  _bounds(b);
  _lines(b);
  _vines(b);
  for (const e of b.links) {
    let best = -1, bestK = Infinity;
    for (let y = 0; y < b.h; y++) for (let x = 0; x < b.w; x++) {
      const i = b.at(x, y);
      if (b.room[i] === 0 || b.top[i] - b.step[i] < 2 || b.inside(x + DIRS[e][0], y + DIRS[e][1])) continue;
      const k = Math.abs(x - (b.w - 1) * 0.5) + Math.abs(y - (b.h - 1) * 0.5);
      if (k < bestK) { bestK = k; best = i; }
    }
    if (best >= 0) b.add('link_arch', best % b.w, Math.trunc(best / b.w), b.step[best], e);
  }
  if (b.towerCell[0] >= 0) b.add('bell_tower', b.towerCell[0], b.towerCell[1], b.step[b.at(b.towerCell[0], b.towerCell[1])], b.door[3]);
  else if (b.type === 'chapel' && b.door[0] >= 0) {
    const i = b.at(b.door[0], b.door[1]);
    b.add('bell_gable', b.door[0], b.door[1], b.top[i], b.door[3]);
  }
  for (let y = 0; y < b.h; y++) for (let x = 0; x < b.w; x++) {
    const i = b.at(x, y);
    if (b.room[i] === 0 && b.court[i] === 0) continue;
    const rise = b.origin + b.step[i] * STOREY - b.ground[i];
    if (rise > -0.05) b.add('plinth', x, y, b.step[i], 0, { height: rise + PLINTH_SINK, scaleY: rise + PLINTH_SINK });
  }
}

// A Dalmatian chapel's campanile: a court cell beside the church, not the
// gate's nor before the door, nearest the door.
function _towerSite(b, clear, key) {
  if (b.type !== 'chapel' || b.style !== 'dalmatian_stone' || b.door[0] < 0) return;
  let best = Infinity;
  for (let y = 0; y < b.h; y++) for (let x = 0; x < b.w; x++) {
    const i = b.at(x, y);
    if (b.court[i] === 0 || clear.has(key(x, y))) continue;
    let beside = false;
    for (let d = 0; d < 4; d++) { const nx = x + DIRS[d][0], ny = y + DIRS[d][1]; if (b.inside(nx, ny) && b.room[b.at(nx, ny)] === 1) beside = true; }
    if (!beside) continue;
    const k = Math.hypot(x - b.door[0], y - b.door[1]);
    if (k < best) { best = k; b.towerCell = [x, y]; }
  }
}

function _gateSlot(b) {
  if (b.type === 'chapel') return null;
  for (let y = 0; y < b.h; y++) for (let x = 0; x < b.w; x++) {
    const i = b.at(x, y), d = b.entrance;
    if (b.court[i] === 0 || b.inside(x + DIRS[d][0], y + DIRS[d][1])) continue;
    if (b.walk[i] === 1 && d % 2 === b.downhill % 2) continue;
    if (b.hints[d] === 'plot' && b.type !== 'farmhouse') continue;
    return [x, y, d];
  }
  return null;
}

function _yard(b) {
  const cells = [], index = new Map(), clear = new Set(), key = (x, y) => x + ',' + y;
  if (b.door[0] >= 0) clear.add(key(b.door[0] + DIRS[b.door[3]][0], b.door[1] + DIRS[b.door[3]][1]));
  clear.add(key(b.stairCell[0], b.stairCell[1]));
  const gate = _gateSlot(b);
  if (gate) clear.add(key(gate[0], gate[1]));
  _towerSite(b, clear, key);
  for (let y = 0; y < b.h; y++) for (let x = 0; x < b.w; x++) {
    const i = b.at(x, y);
    if (b.court[i] === 0) continue;
    let up = -1;
    for (let d = 0; d < 4; d++) {
      const nx = x + DIRS[d][0], ny = y + DIRS[d][1];
      if (b.inside(nx, ny) && b.court[b.at(nx, ny)] === 1 && b.step[b.at(nx, ny)] === b.step[i] + 1) up = d;
    }
    if (up >= 0) { b.add('court_steps', x, y, b.step[i], (up + 2) % 4); b.stepped.add(key(x, y)); continue; }
    index.set(key(x, y), cells.length); cells.push([x, y]);
  }
  if (!cells.length) return;
  const base = YARD_WEIGHTS[b.type] || YARD_WEIGHTS.house, domains = [], weights = [], edges = [];
  for (const [x, y] of cells) {
    const i = b.at(x, y), w = base.slice();
    if (b.garden[i] === 1) {
      for (let k = 0; k < NY; k++) w[k] *= 0.15;
      w[Y.PAVE] = 0; w[Y.GARDEN] = 2.0; w[Y.VEG] += 0.6; w[Y.OLIVE] += 0.6; w[Y.CITRUS] += 0.6; w[Y.VINE] += 0.5;
    }
    if (b.style === 'italian_amalfi' || b.style === 'italian_ligurian') { w[Y.CITRUS] *= 2.5; w[Y.VINE] *= 1.5; }
    else if (b.style === 'greek_cycladic') { w[Y.OVEN] *= 1.6; w[Y.CISTERN] *= 1.5; w[Y.CITRUS] *= 0.4; }
    else if (b.style === 'hydra_stone') { w[Y.WELL] *= 1.5; w[Y.CISTERN] *= 1.8; w[Y.CITRUS] *= 0.5; }
    else if (b.style === 'dalmatian_stone') { w[Y.WELL] *= 1.2; w[Y.CISTERN] *= 1.8; w[Y.OLIVE] *= 1.5; w[Y.VINE] *= 1.3; w[Y.CITRUS] *= 0.5; }
    let dom = (1 << NY) - 1;
    if (clear.has(key(x, y)) || b.walk[i] === 1) dom = b.garden[i] === 0 ? _mask([Y.PAVE, Y.POTS]) : _mask([Y.GARDEN, Y.POTS]);
    if ((x === b.stairCell[0] && y === b.stairCell[1]) || (x === b.towerCell[0] && y === b.towerCell[1])) dom = _mask([Y.PAVE]);
    if (b.walk[i] === 1 && b.garden[i] === 0) dom = _mask([Y.PAVE, Y.POTS]);
    for (const k of [Y.PAVE, Y.GARDEN, Y.POTS]) if (dom & (1 << k) && w[k] <= 0) w[k] = 0.5;
    domains.push(dom); weights.push(w);
    for (const d of [0, 1]) { const n = index.get(key(x + DIRS[d][0], y + DIRS[d][1])); if (n !== undefined) edges.push([index.get(key(x, y)), n, 0]); }
  }
  const solved = wfcSolve(NY, domains, weights, edges, [TABLES.yardNext], b.rng.randi());
  cells.forEach(([x, y], k) => {
    const i = b.at(x, y);
    const pick = solved.ok ? solved.choice[k] : (b.garden[i] === 1 ? Y.GARDEN : Y.PAVE);
    let rot = b.rng.randi() % 4;
    const backs = [];
    for (let d = 0; d < 4; d++) { const nx = x + DIRS[d][0], ny = y + DIRS[d][1]; if (b.inside(nx, ny) && b.room[b.at(nx, ny)] === 1) backs.push(d); }
    if (backs.length) rot = (backs[b.rng.randi() % backs.length] + 2) % 4;
    if (pick === Y.PAVE) rot = 0;
    b.add(YARD_IDS[pick], x, y, b.step[i], rot);
  });
}

function _bounds(b) {
  const slots = [], index = new Map(), domains = [], weights = [], key = (x, y, d) => x + ',' + y + ',' + d;
  const gate = _gateSlot(b), homes = b.type === 'house' || b.type === 'farmhouse', sw = BOUND_STYLE[b.style];
  for (let y = 0; y < b.h; y++) for (let x = 0; x < b.w; x++) {
    const i = b.at(x, y);
    if (b.court[i] === 0) continue;
    for (let d = 0; d < 4; d++) {
      if (b.inside(x + DIRS[d][0], y + DIRS[d][1])) continue;
      if (b.walk[i] === 1 && d % 2 === b.downhill % 2) continue;
      const hint = b.hints[d];
      let w = [0, 0, 0, 0, 0, 0, 0, 0];
      if (gate && gate[0] === x && gate[1] === y && gate[2] === d) w[B.GATE] = 1;
      else if (b.type === 'chapel') w[B.WALL] = 1;
      else if (hint === 'plot') {
        if (d >= 2 && b.type !== 'farmhouse') continue;
        w = [1.2, 0.5, 0, 0.6, 1.1, 1.0, 0.3, 0.6];
        if (b.type === 'farmhouse') w[B.OPEN] = 0;
      } else if (hint === 'road') {
        if (!homes) continue;
        w = [0, 1.0, 0, 0.6, 0.8, 0.7, 0.8, 0.7];
      } else if (hint === 'sea' || hint === 'cliff') w = [0, 1.0, 0, 0.4, 0, 0, 2.0, 0.3];
      else w = [0.4, 1.0, 0, 0.8, 1.0, 0.8, 0.6, 0.7];
      if (b.type === 'farmhouse') { w[B.DRYSTONE] *= 3; w[B.FENCE] *= 1.5; w[B.WALL] *= 0.5; }
      for (let k = 0; k < NB; k++) if (k !== B.GATE) w[k] *= sw[k];
      let dom = 0;
      for (let k = 0; k < NB; k++) if (w[k] > 0) dom |= 1 << k;
      index.set(key(x, y, d), slots.length); slots.push([x, y, d]); domains.push(dom); weights.push(w);
    }
  }
  if (!slots.length) return;
  const edges = [];
  for (const [x, y, d] of slots) {
    const a = index.get(key(x, y, d)), al = DIRS[(d + 1) % 4];
    const next = index.get(key(x + al[0], y + al[1], d));
    if (next !== undefined) edges.push([a, next, 0]);
    const corner = index.get(key(x, y, (d + 1) % 4));
    if (corner !== undefined) edges.push([a, corner, 0]);
  }
  const solved = wfcSolve(NB, domains, weights, edges, [TABLES.boundNext], b.rng.randi());
  slots.forEach(([x, y, d], k) => {
    const isGate = gate && gate[0] === x && gate[1] === y && gate[2] === d;
    const pick = solved.ok ? solved.choice[k] : (isGate ? B.GATE : B.WALL);
    if (pick !== B.OPEN) b.add(BOUND_IDS[pick], x, y, b.step[b.at(x, y)], d);
  });
}

function _tallBeside(b, x, y, floorStep) {
  if (!b.inside(x, y)) return false;
  const j = b.at(x, y);
  return b.room[j] === 1 && b.top[j] >= floorStep + 2 && b.step[j] <= floorStep + 1;
}

function _lines(b) {
  for (let y = 0; y < b.h; y++) for (let x = 0; x < b.w; x++) {
    const i = b.at(x, y);
    if (b.court[i] === 0 || b.stepped.has(x + ',' + y) || (x === b.stairCell[0] && y === b.stairCell[1])) continue;
    for (const d of [0, 1]) {
      const ax = x + DIRS[d][0], ay = y + DIRS[d][1], ox = x - DIRS[d][0], oy = y - DIRS[d][1];
      const ta = _tallBeside(b, ax, ay, b.step[i]), to = _tallBeside(b, ox, oy, b.step[i]);
      let p = 0;
      if (ta && to) p = 0.6;
      else if (ta && !b.inside(ox, oy) && ['plot', 'road'].includes(b.hints[(d + 2) % 4])) p = 0.3;
      else if (to && !b.inside(ax, ay) && ['plot', 'road'].includes(b.hints[d])) p = 0.3;
      if (p > 0 && b.rng.randf() < p) { b.add('line_across', x, y, b.step[i] + 1, d === 0 ? 1 : 0); break; }
    }
  }
}

function _vines(b) {
  const p = VINE_CHANCE[b.style];
  for (let s = 0; s < b.faceSlots.length; s++) {
    const [x, y, level, d] = b.faceSlots[s];
    if (level !== b.step[b.at(x, y)]) continue;
    if (b.faceChoice[s] !== F.BLANK && b.faceChoice[s] !== F.NICHE) continue;
    const nx = x + DIRS[d][0], ny = y + DIRS[d][1];
    if (b.inside(nx, ny)) { if (b.court[b.at(nx, ny)] === 0) continue; }
    else if (b.hints[d] === 'plot') continue;
    if (b.rng.randf() < p) b.add('wall_vine', x, y, level, d);
  }
  for (const m of b.modules.slice())
    if (['court_wall', 'edge_brick', 'edge_drystone'].includes(m.moduleId) && b.rng.randf() < p * 0.5)
      b.add('wall_vine', m.x, m.y, m.level, m.rotation, { scaleY: 0.55 });
}

function _stair(b) {
  for (let y = 0; y < b.h; y++) for (let x = 0; x < b.w; x++) {
    const i = b.at(x, y);
    if (b.court[i] === 0) continue;
    for (let d = 0; d < 4; d++) {
      const nx = x + DIRS[d][0], ny = y + DIRS[d][1];
      if (!b.inside(nx, ny)) continue;
      const j = b.at(nx, ny);
      if (b.room[j] === 1 && b.top[j] - b.step[i] === 1) {
        let s = -1;
        for (let k = 0; k < b.roofSlots.length; k++) if (b.roofSlots[k][0] === nx && b.roofSlots[k][1] === ny) s = k;
        if (s >= 0 && TERRACE_LIKE.includes(b.roofChoice[s])) { b.add('stair', x, y, b.step[i], (d + 2) % 4); b.stairCell = [x, y]; return; }
      }
    }
  }
}

export function buildPlot(plot, type) {
  const b = new Site(plot, type);
  _massing(b); _carve(b);
  const facesOk = _facade(b), roofsOk = _roofs(b);
  _dress(b);
  return { type: b.type, style: b.style, modules: b.modules, cellSize: b.cell, storey: STOREY, originHeight: b.origin,
    yaw: plot.yaw ?? 0, fallback: !(facesOk && roofsOk) };
}

// ---- the dresser and the tints (med_dresser.gd, med_kit.gd) ----------------
const TYPE_FOR = { house: 'house', farmhouse: 'farmhouse', workshop: 'workshop', harbor_shed: 'harbor_shed', chapel: 'chapel',
  market: 'market', shop: 'market', tavern: 'house', villa: 'house', warehouse: 'harbor_shed' };
const WHITES = ['#f6f3ec', '#f3efe6', '#f8f6f1', '#efebe2'], ACCENTS = ['#efdcb4', '#e3ecf0', '#f0d9d2'];
const LIGURIAN = ['#e3b04b', '#e7a3a0', '#f1d36b', '#a9cdb8', '#e9c07a', '#d98f72', '#f0d8a8'];
const HYDRA = ['#d6d0c3', '#dcd6c9', '#cfc8ba', '#e2dccf', '#f0ebe1'];
const DALMATIAN = ['#e4ddcc', '#dcd4c1', '#d6cdb8', '#ebe5d6', '#cfc6b1', '#e0d6c0'];
const PASTELS = ['#e8c27a', '#e6a99a', '#f0e2c0', '#f2d27c', '#e9b48a', '#f3ead8', '#dcc7a0'];
export function tint(style, seed) {
  const r = _rng(seed, 'tint'), pick = (a) => a[r.randi() % a.length];
  if (style === 'italian_amalfi') return pick(PASTELS);
  if (style === 'italian_ligurian') return pick(LIGURIAN);
  if (style === 'hydra_stone') return pick(HYDRA);
  if (style === 'dalmatian_stone') return pick(DALMATIAN);
  if (r.randf() < 0.1) return pick(ACCENTS);
  return pick(WHITES);
}
export function dress(plot) {
  const kind = plot.buildingType ?? '';
  if (!(kind in TYPE_FOR)) return null;
  const b = buildPlot(plot, TYPE_FOR[kind]);
  for (const m of b.modules) m.moduleId = b.style + '/' + m.moduleId;
  b.tint = tint(b.style, plot.seed | 0);
  return b;
}

// ---- a whole island (studies/island_town_on_island.gd _plots + _export) -----
// `contract` is toContractJSON(world). Gives {instances: [{m, p [x,y,z], r, sy?, c}],
// buildings, fallbacks, ms} in the island's own frame: x and z in metres about
// the grid's middle (the engine's world x/z), y the island's height (sea at 0;
// the engine's y is this plus grid.engine.seaY).
export function dressIsland(contract) {
  const t0 = (typeof performance !== 'undefined' ? performance : Date).now();
  const g = contract.grid, W = g.width, H = g.height, cell = g.cellSize;
  const ox = g.engine.worldOriginX, oz = g.engine.worldOriginZ;
  const heights = contract.layers.height, terrain = contract.layers.terrain, legend = contract.legend.terrain;
  const heightAt = (x, z) => {
    const gx = Math.max(0, Math.min(W - 1.001, (x - ox) / cell)), gz = Math.max(0, Math.min(H - 1.001, (z - oz) / cell));
    const i = gx | 0, j = gz | 0, u = gx - i, v = gz - j;
    const a = heights[j * W + i], b = heights[j * W + i + 1], c = heights[(j + 1) * W + i], d = heights[(j + 1) * W + i + 1];
    return (a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v;
  };
  // Basis(UP, yaw) * (x, 0, z), as Godot turns it.
  const turn = (yaw, x, z) => [x * Math.cos(yaw) + z * Math.sin(yaw), -x * Math.sin(yaw) + z * Math.cos(yaw)];
  const r = _rng(contract.seed, 'plots'), vs = contract.villages || [], chapelFor = new Set();
  const instances = [];
  let buildings = 0, fallbacks = 0;
  for (const p of contract.plots) {
    const rect = p.rect, pw = rect.w, ph = rect.h, yaw = p.yaw ?? 0;
    const mid = [ox + (rect.x + (pw - 1) * 0.5) * cell, oz + (rect.y + (ph - 1) * 0.5) * cell];
    const off = turn(yaw, (pw - 1) * cell * 0.5, (ph - 1) * cell * 0.5), corner = [mid[0] - off[0], mid[1] - off[1]];
    const hs = [];
    for (let y = 0; y < ph; y++) for (let x = 0; x < pw; x++) {
      const o = turn(yaw, x * cell, y * cell); hs.push(heightAt(corner[0] + o[0], corner[1] + o[1]));
    }
    const plot = Object.assign({}, p, { heights: hs, cellSize: cell, entranceEdge: 'N', roadCell: { x: rect.x + Math.trunc(pw / 2), y: rect.y - 1 },
      edgeHints: { N: 'road', S: 'open', E: 'plot', W: 'plot' } });
    const t = terrain[rect.y * W + rect.x];
    let kind = 'house', nearV = -1, best = 1e9;
    for (let k = 0; k < vs.length; k++) { const dd = Math.hypot(vs[k].x - rect.x, vs[k].y - rect.y); if (dd < best) { best = dd; nearV = k; } }
    if (legend[t] === 'harbor' || p.baseHeight < 4) kind = 'harbor_shed';
    else if (nearV >= 0 && !chapelFor.has(nearV) && best < 14) { kind = 'chapel'; chapelFor.add(nearV); }
    else {
      const roll = r.randf();
      if (roll < 0.08) kind = 'market'; else if (roll < 0.16) kind = 'workshop'; else if (roll < 0.24 && best > 25) kind = 'farmhouse';
    }
    plot.buildingType = kind;
    const b = dress(plot);
    if (!b) continue;
    buildings++; if (b.fallback) fallbacks++;
    for (const m of b.modules) {
      const o = turn(yaw, m.x * cell, m.y * cell);
      const e = { m: m.moduleId, p: [corner[0] + o[0], b.originHeight + m.level * b.storey, corner[1] + o[1]],
        r: yaw + m.rotation * Math.PI * 0.5, c: b.tint };
      if (m.scaleY !== undefined) e.sy = m.scaleY;
      instances.push(e);
    }
  }
  return { instances, buildings, fallbacks, ms: Math.round((typeof performance !== 'undefined' ? performance : Date).now() - t0) };
}
