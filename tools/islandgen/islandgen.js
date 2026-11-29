// Mediterranean test island generator (engine-agnostic, no dependencies).
// Produces the World -> (WFC, Core) contract described in
// /mnt/project-files/contracts/island-contract.md
//
// Usage (ES module):
//   import { generateIsland, toContractJSON, applyFoundation } from './islandgen.js'
//   const world = generateIsland({ seed: 1337 })

export const TERRAIN = ['sea', 'beach', 'cliff', 'terrace', 'buildable', 'rock', 'harbor'];
export const VEGETATION = ['none', 'olive', 'cypress', 'maquis', 'vineyard', 'stone_pine', 'prickly_pear', 'wheat'];
export const STYLE = ['greek_cycladic', 'italian_amalfi', 'italian_ligurian', 'hydra_stone', 'dalmatian_stone'];
export const SHAPES = ['round', 'long', 'twin', 'caldera'];
// Shapes only asked for by name (never picked from the seed, so old bakes keep theirs).
export const NAMED_SHAPES = ['archipelago', 'adriatic'];
// The archipelago's layouts (opts.layout; by the seed when not given).
export const ARCHIPELAGO_LAYOUTS = ['satellites', 'chain', 'arc', 'ring', 'scatter', 'twins'];
// The Adriatic's (shape 'adriatic', the Dalmatian coast about 1900): long karst
// islands lying parallel to the coast in rows (Brac, Hvar, Korcula, Vis),
// a scatter of low bare limestone islets in strings (the Kornati), or two big
// islands across a channel with islets in it (Brac and Hvar, the Hvar channel).
export const ADRIATIC_LAYOUTS = ['dalmatian', 'kornati', 'channels'];
// Smaller land climbs more gently, or it is all cliff.
// The harbour's water (m below the sea): off the quays, and the channel out.
const BERTH_DEPTH = 4.0, CHANNEL_DEPTH = 8.5, CHANNEL_WIDTH = 30, SPECK_CELLS = 6;
// The land's height, a share of the shapes' own (the islands sit low in the sea).
const LAND_SCALE = 0.62;
const SHAPE_PEAK = { round: 1, long: 0.45, twin: 0.62, caldera: 0.55, archipelago: 0.8, adriatic: 0.62 };

const T = Object.fromEntries(TERRAIN.map((n, i) => [n, i]));
const V = Object.fromEntries(VEGETATION.map((n, i) => [n, i]));
const S = Object.fromEntries(STYLE.map((n, i) => [n, i]));

// ---------- seeded random + noise ----------
function mulberry32(a) {
  return function () {
    a |= 0; a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function makeNoise(rand) {
  const perm = new Uint8Array(512);
  const p = Array.from({ length: 256 }, (_, i) => i);
  for (let i = 255; i > 0; i--) { const j = (rand() * (i + 1)) | 0; [p[i], p[j]] = [p[j], p[i]]; }
  for (let i = 0; i < 512; i++) perm[i] = p[i & 255];
  const grad = (h, x, y) => {
    switch (h & 7) {
      case 0: return x + y; case 1: return x - y; case 2: return -x + y; case 3: return -x - y;
      case 4: return x; case 5: return -x; case 6: return y; default: return -y;
    }
  };
  const fade = (t) => t * t * t * (t * (t * 6 - 15) + 10);
  const lerp = (a, b, t) => a + (b - a) * t;
  function perlin(x, y) {
    const X = Math.floor(x) & 255, Y = Math.floor(y) & 255;
    x -= Math.floor(x); y -= Math.floor(y);
    const u = fade(x), v = fade(y);
    const aa = perm[perm[X] + Y], ab = perm[perm[X] + Y + 1];
    const ba = perm[perm[X + 1] + Y], bb = perm[perm[X + 1] + Y + 1];
    return lerp(lerp(grad(aa, x, y), grad(ba, x - 1, y), u),
                lerp(grad(ab, x, y - 1), grad(bb, x - 1, y - 1), u), v) * 0.7071;
  }
  function fbm(x, y, oct = 5, lac = 2, gain = 0.5) {
    let s = 0, a = 1, f = 1, n = 0;
    for (let i = 0; i < oct; i++) { s += a * perlin(x * f, y * f); n += a; a *= gain; f *= lac; }
    return s / n;
  }
  function ridged(x, y, oct = 4) {
    let s = 0, a = 1, f = 1, n = 0;
    for (let i = 0; i < oct; i++) { const r = 1 - Math.abs(perlin(x * f, y * f)); s += a * r * r; n += a; a *= 0.5; f *= 2; }
    return s / n;
  }
  return { perlin, fbm, ridged };
}

const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };

// ---------- main ----------
export function generateIsland(opts = {}) {
  const t0 = Date.now();
  const seed = opts.seed ?? 1337;
  const W = opts.width ?? 512, H = opts.height ?? 512;
  const G = W / 256; // the grid's size against the first 256 x 256 island (fractions of the tile scale with it)
  const cellSize = opts.cellSize ?? 3;          // metres
  const peak = opts.peak ?? 200 * Math.sqrt(G) * 1.15;                // noise amplitude in metres (actual summit ends up ~120-150 m)
  const terraceStep = opts.terraceStep ?? 1.8;  // metres per terrace
  const rand = mulberry32(seed);
  const N = makeNoise(rand);
  const n = W * H;

  // The island's shape, one of SHAPES (opts.shape, else from the seed):
  //   round    one massif, a sheer cliff cut on one side (Santorini's outer coast)
  //   long     a narrow ridge island on a bent spine (crescent, S or dogleg), peaks
  //            strung along it (Hydra, Amorgos, Kythnos)
  //   twin     two peaks with a saddle between (Nisyros, Salina's twin cones)
  //   caldera  a ring of land round a flooded crater, a breach to the sea and a
  //            little volcanic islet in the middle (Santorini proper)
  const shape = SHAPES.includes(opts.shape) || NAMED_SHAPES.includes(opts.shape) ? opts.shape : SHAPES[(rand() * SHAPES.length) | 0];
  const cliffAngle = rand() * Math.PI * 2;
  const cdx = Math.cos(cliffAngle), cdy = Math.sin(cliffAngle);
  const coveAngle = cliffAngle + Math.PI + (rand() - 0.5) * 0.8;
  const ox = rand() * 1000, oy = rand() * 1000;
  const islandR = opts.islandRadius ?? 0.46; // fraction of the tile
  // The long axis (long, twin) and the caldera's breach.
  const axis = rand() * Math.PI;
  const ax = Math.cos(axis), ay = Math.sin(axis);
  const twinSplit = 0.14 + rand() * 0.04, twinLean = 0.75 + rand() * 0.25; // second peak's share of the first
  const breach = cliffAngle; // the caldera opens where the round island has its cliff
  const calderaIn = 0.36 + rand() * 0.05; // inner wall radius, share of the outer
  // The long island's bend, from its own stream so the other shapes keep their bakes.
  const lr = mulberry32(seed ^ 0x5bd1e995), sgn = () => (lr() < 0.5 ? -1 : 1);
  const bendKind = (lr() * 3) | 0; // 0 crescent, 1 S, 2 dogleg
  const longBend = {
    arc: bendKind === 0 ? sgn() * (0.55 + lr() * 0.35) : sgn() * lr() * 0.2,
    s: bendKind === 1 ? sgn() * (0.7 + lr() * 0.4) : 0,
    dog: bendKind === 2 ? sgn() * (0.35 + lr() * 0.2) : 0, dogAt: (lr() - 0.5) * 0.6,
    taper: (lr() - 0.5) * 0.5,
  };

  // The archipelago, one of ARCHIPELAGO_LAYOUTS (opts.layout, else from the seed,
  // on its own stream so the other shapes keep their bakes):
  //   satellites  a main island near the middle and a scatter of smaller ones
  //               round it (the Aeolians)
  //   chain       a line of isles along a meandering axis, the biggest mid-way
  //   arc         isles strung along a curve, a volcanic arc (the South Aegean)
  //   ring        a ring of isles round a shallow lagoon, maybe an islet in it
  //   scatter     many smallish isles of like size (the Cyclades)
  //   twins       two big islands across a strait, a few islets by them
  // Each isle a round massif (x, y its centre in the tile's share, r its
  // radius), a channel of sea left between any two; the biggest first.
  const isles = [];
  let layout = null;
  const isAdriatic = shape === 'adriatic';
  if (shape === 'archipelago' || isAdriatic) {
    const ar = mulberry32(seed ^ 0x2c1b3c6d);
    const lay = mulberry32(seed ^ 0x7f4a7c15);
    const pool = isAdriatic ? ADRIATIC_LAYOUTS : ARCHIPELAGO_LAYOUTS;
    layout = pool.includes(opts.layout) ? opts.layout : pool[(lay() * pool.length) | 0];
    // An isle's radius toward a direction (an isle may be long: `e` times r
    // along its own angle `ang`, r across).
    const radTo = (c, th) => {
      const e = c.e ?? 1, f = th - (c.ang ?? 0);
      return (c.r * e) / Math.hypot(Math.cos(f), e * Math.sin(f));
    };
    // The land shows to about 0.6 of an isle's r (the shelf and beach past it),
    // so the new layouts pack by that; the satellites keep their old spacing.
    const gapK = layout === 'satellites' ? 1.12 : (layout === 'chain' || layout === 'arc' || isAdriatic ? 0.92 : 0.8);
    const fits = (c) => {
      const ex = Math.max(radTo(c, 0), radTo(c, Math.PI)), ey = Math.max(radTo(c, Math.PI / 2), radTo(c, -Math.PI / 2));
      const edge = layout === 'satellites' ? 0.47 : 0.47 + 0.3 * Math.min(ex, ey);
      if (Math.abs(c.x) + ex > edge || Math.abs(c.y) + ey > edge) return false;
      // Leave a channel (sea at least ~a tenth of the smaller radius) between isles.
      return !isles.some((o) => {
        const th = Math.atan2(c.y - o.y, c.x - o.x);
        return Math.hypot(o.x - c.x, o.y - c.y) < (radTo(o, th) + radTo(c, th + Math.PI)) * gapK;
      });
    };
    // An isle at (x, y), shrunk a step at a time until it fits (none under 0.035).
    const place = (x, y, r, e = 1, ang = 0) => {
      for (; r >= 0.035; r *= 0.85) if (fits({ x, y, r, e, ang })) { isles.push({ x, y, r, e, ang }); return true; }
      return false;
    };
    const a0 = lay() * Math.PI * 2, ux = Math.cos(a0), uy = Math.sin(a0);
    if (layout === 'satellites') {
      isles.push({ x: (ar() - 0.5) * 0.12, y: (ar() - 0.5) * 0.12, r: 0.22 + ar() * 0.06 });
      const want = 4 + ((ar() * 4) | 0);
      for (let tries = 0; isles.length < want + 1 && tries < 400; tries++) {
        const r = 0.06 + ar() * 0.1, a = ar() * Math.PI * 2, at = 0.2 + ar() * 0.24;
        const c = { x: Math.cos(a) * at, y: Math.sin(a) * at, r };
        if (fits(c)) isles.push(c);
      }
    } else if (layout === 'chain') {
      // Long isles nose to tail along a meandering axis, each lying along it.
      const count = 3 + ((lay() * 3) | 0), big = (lay() - 0.5) * 0.8, wig = 0.03 + lay() * 0.04, ph = lay() * 6.3;
      const span = 0.92, step = span / count;
      for (let i = 0; i < count; i++) {
        const t = ((i + 0.5) / count) * 2 - 1, along = t * span * 0.5, off = Math.sin(t * 2.6 + ph) * wig;
        const r = 0.08 + 0.05 * Math.exp(-((t - big) ** 2) * 2.2) + lay() * 0.02;
        const e = Math.max(1, (step / (2 * gapK) * 0.97) / r);
        const tilt = Math.cos(t * 2.6 + ph) * wig * 2.6 / (span * 0.5) + (lay() - 0.5) * 0.3;
        place(ux * along - uy * off, uy * along + ux * off, r, e, a0 + tilt);
      }
    } else if (layout === 'arc') {
      // Isles strung along a curve, each lying along it.
      const bend = 0.42 + lay() * 0.18, span = 1.3 + lay() * 0.3, count = 3 + ((lay() * 3) | 0);
      // The curve's centre off one side, the arc bowing out through the middle.
      const cx = -ux * bend, cy = -uy * bend, R = bend + 0.04, step = (R * span) / count;
      for (let i = 0; i < count; i++) {
        const t = ((i + 0.5) / count) * 2 - 1, a = a0 + t * span * 0.5 + (lay() - 0.5) * 0.06;
        const r = 0.08 + 0.05 * (1 - Math.abs(t)) + 0.02 * lay();
        place(cx + Math.cos(a) * R, cy + Math.sin(a) * R, r, Math.max(1, (step / (2 * gapK) * 0.97) / r), a + Math.PI / 2);
      }
    } else if (layout === 'ring') {
      const count = 5 + ((lay() * 3) | 0), R = 0.3 + lay() * 0.04;
      for (let i = 0; i < count; i++) {
        const a = a0 + (i / count) * Math.PI * 2 + (lay() - 0.5) * 0.3, rr = R + (lay() - 0.5) * 0.05;
        place(Math.cos(a) * rr, Math.sin(a) * rr, 0.12 + lay() * 0.05);
      }
      if (lay() < 0.6) place((lay() - 0.5) * 0.06, (lay() - 0.5) * 0.06, 0.05 + lay() * 0.03);
    } else if (layout === 'scatter') {
      const want = 7 + ((lay() * 4) | 0);
      for (let tries = 0; isles.length < want && tries < 600; tries++) {
        const c = { x: (lay() - 0.5) * 0.84, y: (lay() - 0.5) * 0.84, r: 0.09 + lay() * 0.06 };
        if (fits(c)) isles.push(c);
      }
    } else if (layout === 'twins') {
      const gap = 0.22 + lay() * 0.03, lean = (lay() - 0.5) * 0.08;
      place(ux * gap - uy * lean, uy * gap + ux * lean, 0.19 + lay() * 0.04);
      place(-ux * gap + uy * lean, -uy * gap - ux * lean, 0.17 + lay() * 0.04);
      const want = isles.length + 2 + ((lay() * 3) | 0);
      for (let tries = 0; isles.length < want && tries < 300; tries++) {
        const a = lay() * Math.PI * 2, at = 0.18 + lay() * 0.24;
        const c = { x: Math.cos(a) * at, y: Math.sin(a) * at, r: 0.045 + lay() * 0.04 };
        if (fits(c)) isles.push(c);
      }
    }
    // The Adriatic: everything lies along the coast's line (NW-SE on the real
    // one; here a0), long and narrow.
    const along = (t, c) => [ux * t - uy * c, uy * t + ux * c];
    if (layout === 'dalmatian') {
      // Rows of long islands, the outer ones staggered, a few islets between.
      const rows = 3 + ((lay() * 2) | 0);
      for (let k = 0; k < rows; k++) {
        const c = -0.32 + (k / (rows - 1)) * 0.64 + (lay() - 0.5) * 0.04;
        const pieces = lay() < 0.55 ? 1 : 2;
        for (let q = 0; q < pieces; q++) {
          const len = (pieces === 1 ? 0.62 : 0.3) * (0.8 + lay() * 0.3);
          const t = pieces === 1 ? (lay() - 0.5) * 0.2 : (q === 0 ? -0.22 : 0.22) + (lay() - 0.5) * 0.06;
          const r = 0.055 + lay() * 0.025;
          place(...along(t, c), r, Math.max(1.2, len / 2 / r), a0 + (lay() - 0.5) * 0.12);
        }
      }
      for (let tries = 0, extra = 3 + ((lay() * 4) | 0); extra > 0 && tries < 200; tries++) {
        const r = 0.03 + lay() * 0.025, [x, y] = along((lay() - 0.5) * 0.8, (lay() - 0.5) * 0.8);
        if (fits({ x, y, r, e: 1.6, ang: a0 })) { isles.push({ x, y, r, e: 1.6, ang: a0 }); extra--; }
      }
    } else if (layout === 'kornati') {
      // Strings of low islets, each lying along the string.
      const strings = 4 + ((lay() * 3) | 0);
      for (let k = 0; k < strings; k++) {
        const c = -0.36 + (k / (strings - 1)) * 0.72, n = 3 + ((lay() * 4) | 0), off = (lay() - 0.5) * 0.2;
        for (let q = 0; q < n; q++) {
          const t = off + (q / Math.max(1, n - 1) - 0.5) * 0.7 + (lay() - 0.5) * 0.05;
          const r = 0.035 + lay() * 0.03;
          place(...along(t, c + (lay() - 0.5) * 0.05), r, 1.3 + lay() * 1.2, a0 + (lay() - 0.5) * 0.25);
        }
      }
    } else if (layout === 'channels') {
      // Two big long islands across a channel, islets in it and off the ends.
      const gap = 0.17 + lay() * 0.04;
      place(...along((lay() - 0.5) * 0.1, -gap), 0.1 + lay() * 0.02, 2.4 + lay() * 0.6, a0 + (lay() - 0.5) * 0.1);
      place(...along((lay() - 0.5) * 0.1, gap), 0.09 + lay() * 0.02, 2.4 + lay() * 0.6, a0 + (lay() - 0.5) * 0.1);
      for (let tries = 0, extra = 3 + ((lay() * 4) | 0); extra > 0 && tries < 300; tries++) {
        const r = 0.03 + lay() * 0.03, [x, y] = along((lay() - 0.5) * 0.85, (lay() - 0.5) * 0.85);
        if (fits({ x, y, r, e: 1.5, ang: a0 })) { isles.push({ x, y, r, e: 1.5, ang: a0 }); extra--; }
      }
    }
    isles.sort((p, q) => q.r * Math.sqrt(q.e ?? 1) - p.r * Math.sqrt(p.e ?? 1));
  }

  // Per shape: d (0 centre .. 1 the coast, past 1 sea) and prof (0..1, the massif's
  // height share there); `cut` the sheer seaward cliff weight.
  const form = (dx, dy, wobble) => {
    const along = dx * ax + dy * ay, across = -dx * ay + dy * ax;
    const R = islandR + wobble;
    if (shape === 'long') {
      const along01 = along / (R * 0.98);
      // The spine bends: a crescent, an S or a dogleg, plus a slow meander, and the
      // island swells and pinches along its length (no real ridge island is straight).
      const t = clamp(along01, -1.2, 1.2);
      const bendC = longBend.arc * (t * t - 0.33) + longBend.s * (t * t * t - 0.6 * t)
        + longBend.dog * (Math.tanh((t - longBend.dogAt) * 4) - Math.tanh(-longBend.dogAt * 4))
        + N.fbm(t * 1.6 + ox + 71, oy - 13, 3) * 0.35;
      const off = bendC * R * 0.8;
      const w = 0.5 * (1 + longBend.taper * t + N.fbm(t * 2.3 + oy + 7, ox, 3) * 0.45);
      const acr = across - off;
      const d = Math.hypot(along / (R * 0.98), acr / (R * w));
      const spine = 1 - Math.min(1, Math.abs(acr) / (R * w));
      // Peaks strung along the spine.
      const string = 0.65 + 0.35 * Math.cos(along01 * Math.PI * 2.4 + ox);
      return { d, prof: spine * spine * (0.55 + 0.45 * string) * (1 - smooth(0.7, 1.0, Math.abs(along01))) };
    }
    if (shape === 'twin') {
      const r1 = Math.hypot(along - twinSplit, across) / (R * 0.62);
      const r2 = Math.hypot(along + twinSplit, across) / (R * 0.58);
      const k = 0.6, hh = clamp(0.5 + 0.5 * (r2 - r1) / k, 0, 1);
      const d = r2 * (1 - hh) + r1 * hh - k * hh * (1 - hh); // smooth min of the two
      const p1 = Math.max(0, 1 - r1 * 1.15), p2 = Math.max(0, 1 - r2 * 1.15) * twinLean;
      return { d, prof: Math.max(p1 * p1 * (3 - 2 * p1), p2 * p2 * (3 - 2 * p2)) };
    }
    if (shape === 'caldera') {
      const r = Math.hypot(dx, dy) / R;
      const a = Math.atan2(dy, dx) + N.fbm(dx * 6 + ox, dy * 6 + oy, 3) * 0.35, off = Math.abs(Math.atan2(Math.sin(a - breach), Math.cos(a - breach)));
      // The crater's own wobble, so the lagoon is no circle (bays and slumps in its wall).
      const rw = r - N.fbm(dx * 7 + ox + 31, dy * 7 + oy, 4) * 0.22 - N.fbm(dx * 3 + ox - 9, dy * 3 + oy + 4, 3) * 0.12 - N.ridged(dx * 16 + ox, dy * 16 + oy + 5, 3) * 0.04;
      const rim = calderaIn + 0.12;
      // Outer slope down to the coast, inner wall falling sheer to the lagoon.
      let prof = rw > rim ? 1 - smooth(rim, 1.0, r) : smooth(calderaIn - 0.02, rim, rw);
      prof *= 1 - smooth(0.6, 0.25, off) * 0.98; // the breach
      // The rim broken: high crags, low saddles, a second notch or two.
      prof *= 0.45 + 0.55 * smooth(-0.25, 0.3, N.fbm(dx * 5 + ox + 57, dy * 5 + oy - 21, 3));
      return { d: r, prof, inner: rw < rim ? 1 - smooth(calderaIn - 0.06, calderaIn + 0.02, rw) : 0, off };
    }
    if (shape === 'archipelago' || isAdriatic) {
      // Each isle a round massif; the nearest one (by its own radius) wins.
      const k = R / islandR;
      let d = Infinity, prof = 0, amp = 1;
      for (const c of isles) {
        const px = dx - c.x, py = dy - c.y, ca = Math.cos(c.ang ?? 0), sa = Math.sin(c.ang ?? 0);
        const di = Math.hypot((px * ca + py * sa) / (c.e ?? 1), -px * sa + py * ca) / (c.r * k);
        // A small isle is a low one: its relief by its size against a whole
        // island's (radius islandR), so no islet stands as a tower.
        if (di < d) { d = di; amp = clamp(Math.pow((c.r * Math.sqrt(c.e ?? 1)) / islandR, 0.8) * 1.3, 0.18, 1); }
        prof = Math.max(prof, (1 - smooth(0.0, 1.0, di) * 0.75) * Math.sqrt(c.r / isles[0].r));
      }
      return { d, prof, amp };
    }
    const d = Math.hypot(dx, dy) / R;
    return { d, prof: 1 - smooth(0.0, 1.0, d) * 0.6 };
  };

  const height = new Float32Array(n);
  const coastKind = new Float32Array(n); // the shore's cliffiness (baseAt's `cliffy`)
  let lastCliffy = 0;
  const baseAt = (u, v) => {
    const dx = u - 0.5, dy = v - 0.5;
    // Domain warp -> irregular coastline.
    // Two scales of warp: the broad lobes, then headlands and inlets.
    const wx = N.fbm(u * 3 + ox, v * 3 + oy, 4) * 0.12 + N.fbm(u * 11 + ox + 9, v * 11 + oy, 4) * 0.035;
    const wy = N.fbm(u * 3 + ox + 50, v * 3 + oy + 50, 4) * 0.12 + N.fbm(u * 11 + ox, v * 11 + oy + 9, 4) * 0.035;
    const ang = Math.atan2(dy, dx);
    // Plain 2D noise (an angle-keyed one draws spokes from the centre).
    const coastNoise = N.fbm(u * 3.2 + ox + 17, v * 3.2 + oy - 5, 4) * 0.11
      + N.ridged(u * 9 + ox + 3, v * 9 + oy, 3) * 0.035 - 0.02;
    const f = form(dx + wx * (shape === 'caldera' ? 0.85 : 1), dy + wy * (shape === 'caldera' ? 0.85 : 1), coastNoise);
    // The single islands' coast a little in from the shape's own (the gentle
    // shores reach further out than the old steep ones did).
    const d = shape === 'archipelago' || isAdriatic ? f.d : f.d / 0.88;
    const side = (dx * cdx + dy * cdy) / 0.5; // -1 cove side .. +1 cliff side
    const rimBoost = shape === 'round' ? smooth(0.1, 0.8, side) : 0.5;
    // The coast's kind along its length (0 a gentle shore of low ground and
    // beaches, 1 a cliff): broad stretches of each, the round island's
    // seaward side cliffier.
    const cliffy = lastCliffy = smooth(-0.1, 0.12, N.fbm(u * 2.6 + ox - 61, v * 2.6 + oy + 87, 3) + (shape === 'round' ? side * 0.25 : 0));
    // Low plains: broad stretches where the relief lies down (more of them
    // away from the massif's heart).
    const plain = smooth(-0.05, 0.3, N.fbm(u * 1.8 + ox + 113, v * 1.8 + oy - 41, 3)) * (1 - 0.5 * f.prof);
    let h = 0.33 + 0.42 * N.fbm(u * 2.2 + ox, v * 2.2 + oy, 6) + 0.33 * N.ridged(u * 3.4 + ox, v * 3.4 + oy, 5)
      + 0.1 * N.fbm(u * 9 + ox + 21, v * 9 + oy, 4); // knolls and spurs
    h = h * (0.7 + 0.5 * rimBoost) * (0.35 + 0.95 * f.prof) * (1 - 0.65 * plain);
    // The rise from the shore inland: slow off a gentle shore (a coastal
    // plain, then the hills), quick off a cliff.
    const inland = clamp((1 - d) / 0.8, 0, 1);
    const gentle = smooth(0, 1, Math.pow(inland, 1.3)), steep = smooth(0, 0.25, inland);
    h *= gentle + (steep - gentle) * cliffy;
    if (shape === 'round' && side > 0.25) {
      // The sheer seaward cliff on one side.
      const edge = smooth(0.78, 0.88, d), k = smooth(0.25, 0.6, side);
      h = h * (1 - edge * k) - edge * k * 0.3;
    }
    if (shape === 'caldera') {
      // The flooded crater, deep, and the islet of new lava in its middle.
      if (f.inner > 0) h = h * (1 - f.inner) - f.inner * 0.22;
      const islet = 1 - smooth(0.0, 0.13, Math.hypot(dx - wx * 0.3, dy - wy * 0.3) / (islandR + coastNoise));
      if (islet > 0) h = Math.max(h, islet * 0.2 - 0.04 + 0.05 * N.ridged(u * 9 + ox, v * 9 + oy, 3) * islet);
      // The breach runs out to the open sea.
      if (f.off < 0.32 && d < 1.05 && d > calderaIn * 0.75) h = Math.min(h, h * smooth(0.12, 0.32, f.off) - 0.15 * smooth(0.22, 0.08, f.off));
    }
    // Metres: the land (lower than it was, the islands sitting in the sea),
    // a shore step (a metre off a beach, several under a cliff), and the sea
    // floor falling away, slowly off a gentle shore (turquoise shallows),
    // fast under a cliff; the two met over a band as narrow as the coast is steep.
    const landY = h * (f.amp ?? 1) * peak * SHAPE_PEAK[shape] * LAND_SCALE + 0.9 + 16 * cliffy * cliffy * (0.4 + 0.6 * (f.amp ?? 1));
    const seaY = Math.max(-40, -1.2 - Math.max(0, d - 1) * (40 + 140 * cliffy));
    const band = 0.03 - 0.026 * cliffy;
    let y = landY + (seaY - landY) * smooth(1 - band, 1 + band, d);
    // Rocks off the cliffs: a few stacks and reefs in the shallows.
    if (d > 1.01 && d < 1.3) {
      const rk = N.ridged(u * 30 + ox + 7, v * 30 + oy - 3, 1);
      if (rk > 0.965 && cliffy > 0.5 && N.fbm(u * 6 + ox, v * 6 + oy, 2) > 0.1) y = Math.max(y, (rk - 0.965) * 300 * cliffy * smooth(1.2, 1.05, d) - 1.5);
    }
    return y;
  };
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { height[y * W + x] = baseAt(x / (W - 1), y / (H - 1)); coastKind[y * W + x] = lastCliffy; }

  // Find the outer coastline along a ray from the centre (past any lagoon).
  const coastAlong = (a) => {
    let onLand = false;
    for (let r = 0.0; r < 0.7; r += 0.004) {
      const u = 0.5 + Math.cos(a) * r, v = 0.5 + Math.sin(a) * r;
      const x = Math.round(u * (W - 1)), y = Math.round(v * (H - 1));
      if (x < 0 || y < 0 || x >= W || y >= H) return { u, v, r };
      const land = height[y * W + x] > 0;
      if (land && r > (shape === 'caldera' ? islandR * calderaIn : 0)) onLand = true;
      if (onLand && !land) return { u, v, r };
    }
    return { u: 0.5, v: 0.5, r: 0.3 };
  };
  // Harbour cove (Procida / Hydra): a sheltered inlet carved below sea level, with a flat shelf around it.
  const cp = coastAlong(coveAngle);
  const cove = { x: 0.5 + Math.cos(coveAngle) * (cp.r - 0.02 / G), y: 0.5 + Math.sin(coveAngle) * (cp.r - 0.02 / G), r: 0.055 / G * 1.35 };
  // Amphitheatre bowls (Amalfi / Cinque Terre): concave hollows opening to the sea either side of the cove.
  const bowls = [-1, 1].map((s) => {
    const a = coveAngle + s * (0.95 + rand() * 0.35), bp = coastAlong(a);
    return { x: 0.5 + Math.cos(a) * (bp.r - 0.05 / G), y: 0.5 + Math.sin(a) * (bp.r - 0.05 / G), r: (0.06 + rand() * 0.02) / G * 1.5 };
  });
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const u = x / (W - 1), v = y / (H - 1), i = y * W + x;
    let h = height[i];
    const ca = Math.atan2(v - cove.y, u - cove.x);
    const dc = Math.hypot(u - cove.x, v - cove.y) / (cove.r * (1 + 0.45 * N.fbm(Math.cos(ca) * 2 + ox, Math.sin(ca) * 2 + oy, 3) + 0.25 * N.fbm(u * 40 + ox, v * 40 + oy, 2)));
    if (dc < 1) h = Math.min(h, -6 + 4 * dc * dc);                 // water basin
    else if (dc < 1.6) h = Math.min(h, 1.6 + Math.max(0, h - 1.6) * smooth(1.25, 1.6, dc)); // quay shelf
    for (const b of bowls) {
      const db = Math.hypot(u - b.x + N.fbm(u * 14, v * 14, 2) * b.r * 0.6, v - b.y) / b.r;
      if (db < 2.6) { const k = 1 - smooth(0, 2.6, db); if (h > 0) h = h * (1 - 0.4 * k) + 3 * k; }
    }
    height[i] = h;
  }

  // Shelf the harbour: flatten a little quay band around the cove waterline.
  const slope = new Float32Array(n);
  const computeSlope = () => {
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const i = y * W + x;
      const hl = height[y * W + Math.max(0, x - 1)], hr = height[y * W + Math.min(W - 1, x + 1)];
      const hu = height[Math.max(0, y - 1) * W + x], hd = height[Math.min(H - 1, y + 1) * W + x];
      const gx = (hr - hl) / (2 * cellSize), gy = (hd - hu) / (2 * cellSize);
      slope[i] = Math.atan(Math.hypot(gx, gy)) * 180 / Math.PI;
    }
  };
  computeSlope();

  // Distance to sea / to land (cells), BFS.
  const bfsFrom = (isSrc) => {
    const dist = new Int32Array(n).fill(1e9);
    const q = new Int32Array(n); let qh = 0, qt = 0;
    for (let i = 0; i < n; i++) if (isSrc(i)) { dist[i] = 0; q[qt++] = i; }
    while (qh < qt) {
      const i = q[qh++], x = i % W, y = (i / W) | 0, d = dist[i] + 1;
      if (x > 0 && dist[i - 1] > d) { dist[i - 1] = d; q[qt++] = i - 1; }
      if (x < W - 1 && dist[i + 1] > d) { dist[i + 1] = d; q[qt++] = i + 1; }
      if (y > 0 && dist[i - W] > d) { dist[i - W] = d; q[qt++] = i - W; }
      if (y < H - 1 && dist[i + W] > d) { dist[i + W] = d; q[qt++] = i + W; }
    }
    return dist;
  };
  const seaDist = bfsFrom((i) => height[i] <= 0);
  const landDist = bfsFrom((i) => height[i] > 0);
  if (false) {
    const q = new Int32Array(n); let qh = 0, qt = 0;
    while (qh < qt) {
      const i = q[qh++], x = i % W, y = (i / W) | 0, d = seaDist[i] + 1;
      if (x > 0 && seaDist[i - 1] > d) { seaDist[i - 1] = d; q[qt++] = i - 1; }
      if (x < W - 1 && seaDist[i + 1] > d) { seaDist[i + 1] = d; q[qt++] = i + 1; }
      if (y > 0 && seaDist[i - W] > d) { seaDist[i - W] = d; q[qt++] = i - W; }
      if (y < H - 1 && seaDist[i + W] > d) { seaDist[i + W] = d; q[qt++] = i + W; }
    }
  }

  // Beaches only in two short arcs (pebble coves); the rest of the shore stays rocky (scogli).
  const beachAngles = [coveAngle + 0.55 + rand() * 0.3, coveAngle - 1.9 - rand() * 0.4];
  // Beaches along the gentle shores, in stretches (a noise along them), not
  // round the whole coast; the rest stays rocky (scogli). The two arcs by the
  // harbour cove are kept for the old bakes' sake only where the shore is gentle.
  const beachMask = (i) => {
    const x = i % W, y = (i / W) | 0;
    if (coastKind[i] > 0.45) return false;
    const a = Math.atan2(y / (H - 1) - 0.5, x / (W - 1) - 0.5);
    const arc = beachAngles.some((b) => Math.abs(Math.atan2(Math.sin(a - b), Math.cos(a - b))) < 0.22);
    return arc || N.fbm(x * 0.03 * 256 / W + 19, y * 0.03 * 256 / W - 23, 2) > 0.12;
  };
  for (let i = 0; i < n; i++) {
    if (!beachMask(i)) continue;
    const d = seaDist[i];
    if (d > 0 && d <= 7) height[i] = Math.min(height[i], 0.35 * d + 0.2 * Math.max(0, d - 4) ** 2);
    else if (d === 0 && landDist[i] <= 6) height[i] = Math.max(height[i], -0.4 * landDist[i]); // shallow, turquoise water
  }
  computeSlope();

  // Style regions: cliff side = Cycladic, cove side = Amalfi, flanks = Ligurian terraces / Hydra stone.
  const style = new Uint8Array(n);
  const flankSign = (x, y) => ((x / (W - 1) - 0.5) * -cdy + (y / (H - 1) - 0.5) * cdx);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const dx = x / (W - 1) - 0.5, dy = y / (H - 1) - 0.5;
    const side = (dx * cdx + dy * cdy) / 0.5 + N.fbm(x * 0.02 + 7, y * 0.02 + 7, 2) * 0.25;
    const i = y * W + x;
    // The Dalmatian towns (dalmatian_stone: dressed limestone, green shutters,
    // terracotta roofs, campanili; Hvar, Korcula, Trogir), with patches of the
    // Venetian towns' coloured fronts (Rovinj).
    if (isAdriatic) style[i] = N.fbm(x * 0.03 + 91, y * 0.03 - 17, 2) > 0.18 ? S.italian_ligurian : S.dalmatian_stone;
    else if (side > 0.2) style[i] = S.greek_cycladic;
    else if (side < -0.25) style[i] = S.italian_amalfi;
    else style[i] = flankSign(x, y) > 0 ? S.italian_ligurian : S.hydra_stone;
  }

  // Terracing pass: quantise mid slopes into steps (Cinque Terre). Keeps a soft riser.
  const maxH = height.reduce((a, b) => Math.max(a, b), 0);
  const terraceLevel = new Int16Array(n).fill(-1);
  for (let i = 0; i < n; i++) {
    const h = height[i], s = slope[i];
    if (h > 4 && h < maxH * 0.65 && s > 12 && s < 32 && style[i] !== S.greek_cycladic) {
      const step = Math.floor(h / terraceStep);
      const f = h / terraceStep - step;
      const riser = smooth(0.82, 1.0, f); // most of the cell is flat tread
      height[i] = (step + riser) * terraceStep;
      terraceLevel[i] = step;
    }
  }
  computeSlope();

  // Terrain tags.
  const terrain = new Uint8Array(n);
  for (let i = 0; i < n; i++) {
    const h = height[i], s = slope[i];
    let t;
    if (h <= 0) t = T.sea;
    else if (s > 46) t = T.cliff;
    // The shore's own strip (a beach where the coast is gentle, else rocks);
    // low ground further in is the coastal plain's, buildable.
    else if (h < 2.5 && s < 14 && seaDist[i] <= 9) t = beachMask(i) ? T.beach : T.rock;
    else if (terraceLevel[i] >= 0) t = T.terrace;
    else if (s < 11 && h < maxH * 0.8) t = T.buildable;
    else if (s > 34 || h > maxH * 0.85) t = T.rock;
    else t = T.buildable;
    terrain[i] = t;
  }
  // Harbour: beach cells within the cove become quay.
  {
    const cxp = cove.x * (W - 1), cyp = cove.y * (H - 1), r = cove.r * 1.6 * W;
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const i = y * W + x;
      if (Math.hypot(x - cxp, y - cyp) < r && height[i] > 0 && height[i] < 2.5 && seaDist[i] <= 3) {
        terrain[i] = T.harbor; height[i] = Math.max(1.2, Math.min(height[i], 2.0));
      }
    }
    // Dredged for the boats (the ships thread's berthing rules): the water
    // off the quays at least BERTH_DEPTH deep out to about 30 m, easing back
    // to the sea bed's own by 75 m, and a channel CHANNEL_WIDTH wide from the
    // cove out to CHANNEL_DEPTH water, its sides falling gently.
    const quay = bfsFrom((i) => terrain[i] === T.harbor);
    const cell = cellSize;
    // Off the natural shore (not a quay's wall) the dredged bed slopes down
    // from the waterline, so no bank stands as a sheer pale face.
    const shore = bfsFrom((i) => height[i] > 0 && terrain[i] !== T.harbor);
    for (let i = 0; i < n; i++) {
      if (height[i] > 0) continue;
      const m = quay[i] * cell;
      if (m > 75) continue;
      let want = -BERTH_DEPTH * (1 - smooth(30, 75, m));
      if (shore[i] < quay[i]) want = Math.max(want, -(0.6 + shore[i] * cell * 0.3));
      if (height[i] > want) height[i] = want;
    }
    // No rock left standing in the dredged water: islets of a few cells (the
    // reefs and stacks) within 75 m of the quays go under.
    {
      const seen = new Uint8Array(n), stack = [];
      for (let i0 = 0; i0 < n; i0++) {
        if (seen[i0] || height[i0] <= 0 || quay[i0] * cell > 100) continue;
        const comp = []; stack.push(i0); seen[i0] = 1;
        while (stack.length && comp.length <= 200) {
          const i = stack.pop(); comp.push(i);
          const x = i % W, y = (i / W) | 0;
          for (const j of [x > 0 ? i - 1 : -1, x < W - 1 ? i + 1 : -1, y > 0 ? i - W : -1, y < H - 1 ? i + W : -1])
            if (j >= 0 && !seen[j] && height[j] > 0) { seen[j] = 1; stack.push(j); }
        }
        stack.length = 0;
        if (comp.length <= 200) for (const i of comp) height[i] = -BERTH_DEPTH * (1 - smooth(30, 75, quay[i] * cell));
      }
    }
    // No thin fingers of land left between dredged cells (in the land's mesh
    // a cell with deep water on three sides, or on two opposite sides, draws
    // as a pale spike, and a row of them as a spit): within 60 m of the quays
    // they go under, pass after pass until none is left.
    for (let pass = 0; pass < 16; pass++) {
      const sink = [];
      for (let i = W; i < n - W; i++) {
        if (height[i] <= 0 || quay[i] * cell > 60) continue;
        const x = i % W; if (x === 0 || x === W - 1) continue;
        const l = height[i - 1] < -1, r = height[i + 1] < -1, u = height[i - W] < -1, d = height[i + W] < -1;
        if (l + r + u + d >= 3 || (l && r) || (u && d)) sink.push(i);
      }
      if (!sink.length) break;
      for (const i of sink) { height[i] = -BERTH_DEPTH * 0.75; terrain[i] = T.sea; }
    }
    // Anywhere on the map (the town's harbour can be built on any village's
    // shore, not only the bake's cove): no lone cells of land standing in the
    // water. A rock of a cell or a few draws as a pale block, so islets of up
    // to SPECK_CELLS go under, as do cells with deep water on three sides.
    // A sunk cell takes the depth of the water round it, so no pillar stands
    // pale under clear water either.
    const sinkTo = (i) => {
      const x = i % W, y = (i / W) | 0; let sum = 0, k = 0;
      for (let dy = -2; dy <= 2; dy++) for (let dx = -2; dx <= 2; dx++) {
        const xx = x + dx, yy = y + dy;
        if (xx < 0 || yy < 0 || xx >= W || yy >= H) continue;
        const v = height[yy * W + xx]; if (v < 0) { sum += v; k++; }
      }
      return Math.min(-1.5, k ? sum / k : -1.5);
    };
    for (let pass = 0; pass < 4; pass++) {
      const sink = [];
      for (let i = W; i < n - W; i++) {
        if (height[i] <= 0) continue;
        const x = i % W; if (x === 0 || x === W - 1) continue;
        const l = height[i - 1] < -1, r = height[i + 1] < -1, u = height[i - W] < -1, d = height[i + W] < -1;
        if (l + r + u + d >= 3) sink.push(i);
      }
      if (!sink.length) break;
      for (const i of sink.map((i) => [i, sinkTo(i)])) { height[i[0]] = i[1]; terrain[i[0]] = T.sea; }
    }
    {
      const seen = new Uint8Array(n), stack = [];
      for (let i0 = 0; i0 < n; i0++) {
        if (seen[i0] || height[i0] <= 0) continue;
        const comp = []; stack.push(i0); seen[i0] = 1;
        while (stack.length) {
          const i = stack.pop(); comp.push(i);
          const x = i % W, y = (i / W) | 0;
          for (const j of [x > 0 ? i - 1 : -1, x < W - 1 ? i + 1 : -1, y > 0 ? i - W : -1, y < H - 1 ? i + W : -1])
            if (j >= 0 && !seen[j] && height[j] > 0) { seen[j] = 1; stack.push(j); }
        }
        if (comp.length <= SPECK_CELLS) for (const [i, v] of comp.map((i) => [i, sinkTo(i)])) { height[i] = v; terrain[i] = T.sea; }
      }
    }
    // The channel: from the cove's middle straight out along the cove's
    // bearing until the natural sea is deep enough.
    const dirx = Math.cos(coveAngle), diry = Math.sin(coveAngle);
    const half = CHANNEL_WIDTH / 2 / cell, edge = 8 / cell * 2;
    let reach = 0;
    for (let t = 0; t < W; t++) {
      const x = Math.round(cxp + dirx * t), y = Math.round(cyp + diry * t);
      if (x < 0 || y < 0 || x >= W || y >= H) break;
      reach = t;
      if (height[y * W + x] < -CHANNEL_DEPTH - 1 && t > r) break;
    }
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const i = y * W + x;
      if (height[i] > 0) continue;
      const px = x - cxp, py = y - cyp, along = px * dirx + py * diry;
      if (along < 0 || along > reach + edge) continue;
      const off = Math.abs(-px * diry + py * dirx);
      const k = (1 - smooth(half, half + edge, off)) * (1 - smooth(reach, reach + edge, along));
      const want = -CHANNEL_DEPTH * k;
      if (k > 0 && height[i] > want) height[i] = want;
    }
    computeSlope();
  }

  // Roads / mule paths: A* from the harbour to "village seeds" on buildable land.
  const road = new Uint8Array(n);
  const harborCells = []; for (let i = 0; i < n; i++) if (terrain[i] === T.harbor) harborCells.push(i);
  const seeds = pickVillageSeeds({ W, H, terrain, slope, seaDist, rand, count: opts.villages ?? Math.round(6 * G * 0.8), style, must: isAdriatic ? [] : [S.greek_cycladic, S.italian_amalfi] });
  const seedSet0 = new Set([...seeds, ...(harborCells.length ? [harborCells[(harborCells.length / 2) | 0]] : [])]);
  const root = harborCells.length ? harborCells[(harborCells.length / 2) | 0] : seeds[0];
  const nodes = [root, ...seeds];
  // Connect each seed to the nearest already-connected node (minimum spanning style).
  const connected = [root];
  for (const s of seeds) {
    let best = connected[0], bd = Infinity;
    for (const c of connected) {
      const d = Math.hypot((c % W) - (s % W), ((c / W) | 0) - ((s / W) | 0));
      if (d < bd) { bd = d; best = c; }
    }
    const path = astar({ W, H, height, terrain, slope, road, from: s, to: best, cellSize });
    for (const i of path) road[i] = 1;
    connected.push(s);
  }
  // Short spurs out of each village seed so plots can line up.
  for (const s of seeds) {
    for (let k = 0; k < 6; k++) {
      const a = rand() * Math.PI * 2, L = (10 + rand() * 12) * Math.sqrt(G);
      const tx = clamp(Math.round((s % W) + Math.cos(a) * L), 1, W - 2);
      const ty = clamp(Math.round(((s / W) | 0) + Math.sin(a) * L), 1, H - 2);
      const ti = ty * W + tx;
      if (terrain[ti] === T.buildable || terrain[ti] === T.terrace) {
        for (const i of astar({ W, H, height, terrain, slope, road, from: s, to: ti, cellSize })) road[i] = 1;
      }
    }
  }

  // Plots along roads.
  // Houses cluster in the villages and by the harbour, not all along the
  // lanes between them (on the gentler land a lane would be one long street).
  const townDist = bfsFrom((i) => seedSet0.has(i));
  const plots = placePlots({ W, H, terrain, slope, height, road, style, rand, seed, near: (i) => townDist[i] <= 22 * W / 256 });

  // Vegetation, from its own random stream (the plots and villages keep theirs).
  // Patches, not salt and pepper: olive groves on the flats and terraces, stone
  // pine woods on the ridges and headlands, maquis over the rough ground, wheat
  // fields on the open flats between the villages, vineyards on the warm
  // terraces, cypress along the lanes and by the houses. 'none' is open grass.
  const vrand = mulberry32(seed ^ 0x6a09e667);
  const vegetation = new Uint8Array(n);
  const plotMask = new Uint8Array(n);
  for (const p of plots) for (let y = p.rect.y; y < p.rect.y + p.rect.h; y++) for (let x = p.rect.x; x < p.rect.x + p.rect.w; x++) plotMask[y * W + x] = 1;
  const seedSet = new Set(seeds), villageDist = bfsFrom((i) => seedSet.has(i));
  const vs = 256 / W; // noise scales in island fractions, whatever the grid
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const i = y * W + x;
    if (road[i] || plotMask[i]) continue;
    const t = terrain[i], r = vrand();
    if (t === T.sea || t === T.harbor || t === T.cliff && slope[i] > 50) continue;
    const grove = N.fbm(x * 0.045 * vs + 3, y * 0.045 * vs + 9, 4);    // olive groves
    const wood = N.fbm(x * 0.035 * vs + 41, y * 0.035 * vs - 7, 4);    // pine woods
    const scrub = N.fbm(x * 0.08 * vs - 13, y * 0.08 * vs + 2, 3);     // maquis
    const field = N.fbm(x * 0.03 * vs + 77, y * 0.03 * vs + 31, 3);    // wheat
    const hNorm = height[i] / Math.max(1, maxH);
    let v = V.none;
    if (isAdriatic) {
      // Karst: olive groves and vineyards in the walled fields and on the
      // terraces, Aleppo pine woods on the hills, maquis over the rest, wheat
      // only in a few walled fields; the Kornati's islets near bare stone.
      const bare = layout === 'kornati';
      if (t === T.terrace) v = field > 0.1 ? V.vineyard : r < 0.8 ? V.olive : V.none;
      else if (t === T.buildable) {
        if (bare) v = r < 0.12 ? V.maquis : r < 0.14 ? V.olive : V.none;
        else if (wood > 0.05 && hNorm > 0.2) v = r < 0.6 ? V.stone_pine : r < 0.8 ? V.maquis : V.none;
        else if (grove > 0.02) v = r < 0.6 ? V.olive : r < 0.63 ? V.cypress : V.none;
        else if (field > 0.15 && slope[i] < 12 && villageDist[i] > 8 * W / 256) v = r < 0.5 ? V.vineyard : V.wheat;
        else v = r < 0.35 + 0.3 * Math.max(0, scrub) ? V.maquis : r < 0.4 ? V.olive : V.none;
      } else if (t === T.rock) v = bare ? (r < 0.05 ? V.maquis : V.none) : wood > 0.05 && slope[i] < 38 ? (r < 0.45 ? V.stone_pine : r < 0.75 ? V.maquis : V.none) : r < 0.35 ? V.maquis : V.none;
      else if (t === T.cliff) v = r < 0.05 ? V.maquis : V.none;
      else if (t === T.beach) v = r < 0.06 && seaDist[i] > 2 ? V.stone_pine : V.none;
    } else if (t === T.terrace) {
      if (style[i] === S.italian_ligurian || style[i] === S.italian_amalfi) v = terraceLevel[i] % 3 === 0 ? V.olive : (field > 0.05 ? V.vineyard : V.olive);
      else v = field > 0.12 ? V.wheat : grove > -0.1 ? V.olive : V.vineyard;
      if (v === V.olive && r > 0.75) v = V.none; // gaps in the rows
    } else if (t === T.buildable) {
      const far = villageDist[i] > 10 * W / 256;
      if (far && field > 0.02 && slope[i] < 14) v = V.wheat;
      else if (grove > 0.08) v = r < 0.55 ? V.olive : r < 0.6 ? V.cypress : V.none;
      else if (wood > 0.22 && hNorm > 0.25) v = r < 0.45 ? V.stone_pine : r < 0.6 ? V.maquis : V.none;
      else if (scrub > 0.1) v = r < 0.45 ? V.maquis : r < 0.5 ? V.olive : V.none;
      else v = r < 0.04 ? V.olive : r < 0.055 ? V.cypress : r < 0.12 ? V.maquis : V.none;
    } else if (t === T.rock) {
      if (wood > 0.12 && slope[i] < 38) v = r < 0.4 ? V.stone_pine : r < 0.75 ? V.maquis : V.none;
      else v = r < 0.3 + 0.3 * Math.max(0, scrub) ? V.maquis : r < 0.36 && seaDist[i] < 14 ? V.prickly_pear : V.none;
    } else if (t === T.cliff) v = r < 0.06 ? V.maquis : r < 0.08 ? V.prickly_pear : V.none;
    else if (t === T.beach) v = r < 0.03 ? V.prickly_pear : r < 0.05 && seaDist[i] > 2 ? V.stone_pine : V.none;
    // Cypress lines along the lanes, and by the houses.
    const nearRoad = (x > 0 && road[i - 1]) || (x < W - 1 && road[i + 1]) || (y > 0 && road[i - W]) || (y < H - 1 && road[i + W]);
    if (nearRoad && (t === T.buildable || t === T.terrace) && r < 0.1) v = V.cypress;
    else if (nearRoad && v === V.wheat) v = V.none; // a verge between the lane and the field
    vegetation[i] = v;
  }

  const world = {
    version: 0, seed, shape, layout, isles: isles.length, width: W, height: H, cellSize, seaLevel: 0, peak: maxH,
    heights: height, slope, terrain, vegetation, style, road, terraceLevel, plots,
    harbor: harborCells.length ? { cells: harborCells.length, center: { x: root % W, y: (root / W) | 0 } } : null,
    villages: seeds.map((i) => ({ x: i % W, y: (i / W) | 0, style: STYLE[style[i]] })),
    stats: {},
  };
  world.stats = summarize(world, Date.now() - t0);
  return world;
}

function pickVillageSeeds({ W, H, terrain, slope, seaDist, rand, count, style, must = [] }) {
  const cand = [];
  for (let y = 4; y < H - 4; y += 2) for (let x = 4; x < W - 4; x += 2) {
    const i = y * W + x;
    if (terrain[i] !== T.buildable || slope[i] > 9) continue;
    // Prefer flat-ish land near (not on) the sea: harbour villages and caldera rim.
    let flat = 0;
    for (let dy = -3; dy <= 3; dy++) for (let dx = -3; dx <= 3; dx++) {
      const j = (y + dy) * W + x + dx; if (terrain[j] === T.buildable && slope[j] < 12) flat++;
    }
    const score = flat / 49 - Math.abs(seaDist[i] - 14) / 40 + rand() * 0.2;
    cand.push({ i, x, y, score });
  }
  cand.sort((a, b) => b.score - a.score);
  const out = [];
  const minD = Math.max(W, H) * 0.16 / Math.sqrt(W / 256);
  for (const st of must) { const c = cand.find((c) => style[c.i] === st); if (c) out.push(c); }
  for (const c of cand) {
    if (out.every((o) => Math.hypot(o.x - c.x, o.y - c.y) > minD)) out.push(c);
    if (out.length >= count) break;
  }
  return out.map((o) => o.i);
}

function astar({ W, H, height, terrain, slope, road, from, to, cellSize }) {
  const n = W * H;
  const g = new Float32Array(n).fill(Infinity);
  const came = new Int32Array(n).fill(-1);
  const closed = new Uint8Array(n);
  const heap = new MinHeap();
  const tx = to % W, ty = (to / W) | 0;
  const hfun = (i) => Math.hypot((i % W) - tx, ((i / W) | 0) - ty);
  g[from] = 0; heap.push(from, hfun(from));
  const dirs = [[1, 0, 1], [-1, 0, 1], [0, 1, 1], [0, -1, 1], [1, 1, 1.414], [-1, 1, 1.414], [1, -1, 1.414], [-1, -1, 1.414]];
  let iter = 0;
  while (heap.size && iter++ < 4000000) {
    const i = heap.pop();
    if (i === to) break;
    if (closed[i]) continue; closed[i] = 1;
    const x = i % W, y = (i / W) | 0;
    for (const [dx, dy, dl] of dirs) {
      const nx = x + dx, ny = y + dy; if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
      const j = ny * W + nx; if (closed[j]) continue;
      const t = terrain[j];
      if (t === T.sea || t === T.cliff) continue;
      const rise = Math.abs(height[j] - height[i]) / (dl * cellSize);
      // Mule paths tolerate steep climbs (stairs) but prefer contours; reuse existing roads.
      let c = dl * (1 + rise * rise * 12 + (slope[j] > 30 ? 6 : 0));
      if (road[j]) c *= 0.35;
      if (t === T.terrace) c *= 0.9; // terraces have walkable treads
      const ng = g[i] + c;
      if (ng < g[j]) { g[j] = ng; came[j] = i; heap.push(j, ng + hfun(j)); }
    }
  }
  const path = [];
  if (came[to] === -1 && to !== from) return path;
  for (let c = to; c !== -1; c = came[c]) { path.push(c); if (c === from) break; }
  return path;
}

class MinHeap {
  constructor() { this.k = []; this.p = []; }
  get size() { return this.k.length; }
  push(k, p) {
    const K = this.k, P = this.p; let i = K.length; K.push(k); P.push(p);
    while (i > 0) { const pa = (i - 1) >> 1; if (P[pa] <= p) break; K[i] = K[pa]; P[i] = P[pa]; i = pa; }
    K[i] = k; P[i] = p;
  }
  pop() {
    const K = this.k, P = this.p, top = K[0], lk = K.pop(), lp = P.pop();
    if (K.length) {
      let i = 0; const n = K.length;
      for (;;) {
        let l = 2 * i + 1, r = l + 1, m = i, mp = lp;
        if (l < n && P[l] < mp) { m = l; mp = P[l]; }
        if (r < n && P[r] < mp) { m = r; mp = P[r]; }
        if (m === i) break; K[i] = K[m]; P[i] = P[m]; i = m;
      }
      K[i] = lk; P[i] = lp;
    }
    return top;
  }
}

function placePlots({ W, H, terrain, slope, height, road, style, rand, seed, near = () => true }) {
  const taken = new Uint8Array(W * H);
  const plots = [];
  const okCell = (x, y) => {
    if (x < 0 || y < 0 || x >= W || y >= H) return false;
    const i = y * W + x, t = terrain[i];
    return !road[i] && !taken[i] && (t === T.buildable || t === T.terrace) && slope[i] < 26;
  };
  const roadCells = []; for (let i = 0; i < W * H; i++) if (road[i] && near(i)) roadCells.push(i);
  // Shuffle for organic growth.
  for (let i = roadCells.length - 1; i > 0; i--) { const j = (rand() * (i + 1)) | 0; [roadCells[i], roadCells[j]] = [roadCells[j], roadCells[i]]; }
  const sides = [
    // road is on this edge of the plot: plot lies on the opposite side of the road cell
    { edge: 'S', ox: 0, oy: -1 }, { edge: 'N', ox: 0, oy: 1 }, { edge: 'E', ox: -1, oy: 0 }, { edge: 'W', ox: 1, oy: 0 },
  ];
  for (const rc of roadCells) {
    const rx = rc % W, ry = (rc / W) | 0;
    for (const s of sides) {
      // A random footprint first, then a small 3 x 3 house where that will not fit;
      // both sides of a path can take one.
      const tries = [[3 + ((rand() * 4) | 0), 3 + ((rand() * 4) | 0)], [3, 3]];
      for (const [w, h] of tries) {
        let x0, y0;
        if (s.edge === 'S') { x0 = rx - ((w / 2) | 0); y0 = ry - h; }
        if (s.edge === 'N') { x0 = rx - ((w / 2) | 0); y0 = ry + 1; }
        if (s.edge === 'E') { x0 = rx - w; y0 = ry - ((h / 2) | 0); }
        if (s.edge === 'W') { x0 = rx + 1; y0 = ry - ((h / 2) | 0); }
        let ok = true, lo = Infinity, hi = -Infinity, ms = 0;
        for (let y = y0; y < y0 + h && ok; y++) for (let x = x0; x < x0 + w; x++) {
          if (!okCell(x, y)) { ok = false; break; }
          const i = y * W + x; lo = Math.min(lo, height[i]); hi = Math.max(hi, height[i]); ms = Math.max(ms, slope[i]);
        }
        if (!ok || hi - lo > 6) continue;
        for (let y = y0; y < y0 + h; y++) for (let x = x0; x < x0 + w; x++) taken[y * W + x] = 1;
        const cx = x0 + ((w / 2) | 0), cy = y0 + ((h / 2) | 0);
        plots.push({
          id: plots.length, rect: { x: x0, y: y0, w, h }, entranceEdge: s.edge, roadCell: { x: rx, y: ry },
          baseHeight: +((lo + hi) / 2).toFixed(2), heightRange: +(hi - lo).toFixed(2), maxSlope: +ms.toFixed(1),
          style: STYLE[style[cy * W + cx]], seed: (Math.imul(seed, 2654435761) ^ (plots.length * 40503)) >>> 0,
          edgeHints: null,
        });
        break;
      }
    }
  }
  // Edge hints after all plots exist.
  const plotAt = new Int32Array(W * H).fill(-1);
  for (const p of plots) for (let y = p.rect.y; y < p.rect.y + p.rect.h; y++) for (let x = p.rect.x; x < p.rect.x + p.rect.w; x++) plotAt[y * W + x] = p.id;
  const hintFor = (cells) => {
    let c = { road: 0, plot: 0, cliff: 0, sea: 0, open: 0 };
    for (const [x, y] of cells) {
      if (x < 0 || y < 0 || x >= W || y >= H) { c.sea++; continue; }
      const i = y * W + x;
      if (road[i]) c.road++; else if (plotAt[i] >= 0) c.plot++;
      else if (terrain[i] === T.sea) c.sea++; else if (terrain[i] === T.cliff || slope[i] > 35) c.cliff++; else c.open++;
    }
    return Object.entries(c).sort((a, b) => b[1] - a[1])[0][0];
  };
  for (const p of plots) {
    const { x, y, w, h } = p.rect, r = (a, b) => Array.from({ length: b - a }, (_, k) => a + k);
    const hints = {
      N: hintFor(r(x, x + w).map((cx) => [cx, y - 1])),
      S: hintFor(r(x, x + w).map((cx) => [cx, y + h])),
      W: hintFor(r(y, y + h).map((cy) => [x - 1, cy])),
      E: hintFor(r(y, y + h).map((cy) => [x + w, cy])),
    };
    hints[p.entranceEdge] = 'road';
    // Look further for sea/cliff views (matters for caldera-rim and harbour houses).
    p.edgeHints = hints;
  }
  return plots;
}

function summarize(world, ms) {
  const { terrain, vegetation } = world;
  const t = {}, v = {};
  for (let i = 0; i < terrain.length; i++) { t[TERRAIN[terrain[i]]] = (t[TERRAIN[terrain[i]]] || 0) + 1; if (vegetation[i]) v[VEGETATION[vegetation[i]]] = (v[VEGETATION[vegetation[i]]] || 0) + 1; }
  const roads = world.road.reduce((a, b) => a + b, 0);
  const byStyle = {}; for (const p of world.plots) byStyle[p.style] = (byStyle[p.style] || 0) + 1;
  return { generationMs: ms, ...(world.layout ? { layout: world.layout, isles: world.isles } : {}), terrainCells: t, vegetationInstances: v, roadCells: roads, plots: world.plots.length, plotsByStyle: byStyle };
}

// Apply a WFC building's foundation: terrain flattens under the footprint and blends 2 cells outward.
export function applyFoundation(world, plot, foundation, blend = 2) {
  const { width: W, height: H, heights, vegetation } = world, { x, y, w, h } = plot.rect;
  const f = (cx, cy) => foundation[(cy - y) * w + (cx - x)];
  for (let cy = y; cy < y + h; cy++) for (let cx = x; cx < x + w; cx++) { heights[cy * W + cx] = f(cx, cy); vegetation[cy * W + cx] = 0; }
  for (let cy = y - blend; cy < y + h + blend; cy++) for (let cx = x - blend; cx < x + w + blend; cx++) {
    if (cx < 0 || cy < 0 || cx >= W || cy >= H) continue;
    if (cx >= x && cx < x + w && cy >= y && cy < y + h) continue;
    const nx = clamp(cx, x, x + w - 1), ny = clamp(cy, y, y + h - 1);
    const d = Math.max(Math.abs(cx - nx), Math.abs(cy - ny)), k = 1 - d / (blend + 1);
    const i = cy * W + cx; heights[i] = heights[i] * (1 - k) + f(nx, ny) * k;
  }
}

// Contract JSON: per-cell layers are row-major arrays; enum layers are index arrays + legend.
// World placement (ZenScape): the grid is centred on world (0, 0); cell (i, j) has its centre at
// world x = originX + i * cellSize, z = originZ + j * cellSize (+z south). World Y = height + seaY.
export const ENGINE_SEA_Y = -40;
export const CONTOUR_STEP = 3.2;
export function worldOrigin(world) {
  return { x: -((world.width - 1) * world.cellSize) / 2, z: -((world.height - 1) * world.cellSize) / 2 };
}
export function plotWorld(world, p) {
  const o = worldOrigin(world), cs = world.cellSize;
  return {
    x: +(o.x + (p.rect.x - 0.5) * cs).toFixed(2), z: +(o.z + (p.rect.y - 0.5) * cs).toFixed(2),
    w: p.rect.w * cs, d: p.rect.h * cs, baseY: +(p.baseHeight + ENGINE_SEA_Y).toFixed(2),
    roadX: +(o.x + p.roadCell.x * cs).toFixed(2), roadZ: +(o.z + p.roadCell.y * cs).toFixed(2),
  };
}

export function toContractJSON(world) {
  const r2 = (a) => Array.from(a, (v) => Math.round(v * 100) / 100);
  const r1 = (a) => Array.from(a, (v) => Math.round(v * 10) / 10);
  return {
    format: 'island.json', version: world.version, seed: world.seed, shape: world.shape,
    grid: { width: world.width, height: world.height, cellSize: world.cellSize, origin: 'top-left, row-major, x east, y south', seaLevel: 0,
      engine: { worldOriginX: worldOrigin(world).x, worldOriginZ: worldOrigin(world).z, seaY: ENGINE_SEA_Y, contourStep: CONTOUR_STEP, note: 'cell (i,j) centre = (worldOriginX + i*cellSize, worldOriginZ + j*cellSize); world Y = height + seaY' } },
    legend: { terrain: TERRAIN, vegetation: VEGETATION, style: STYLE },
    layers: {
      height: r2(world.heights), slope: r1(world.slope),
      terrain: Array.from(world.terrain), vegetation: Array.from(world.vegetation), style: Array.from(world.style),
      road: Array.from(world.road), terraceLevel: Array.from(world.terraceLevel),
      // One storey (CONTOUR_STEP m) bands: lanes run along the band edges, plots snap to a band.
      contourBand: Array.from(world.heights, (h) => (h > 0 ? Math.floor(h / CONTOUR_STEP) : -1)),
    },
    plots: world.plots.map((p) => {
      const hs = [];
      for (let y = p.rect.y; y < p.rect.y + p.rect.h; y++) for (let x = p.rect.x; x < p.rect.x + p.rect.w; x++) hs.push(Math.round(world.heights[y * world.width + x] * 100) / 100);
      // Downhill: the mean gradient over the footprint and a cell round it; yaw turns the
      // plot so its local S side faces out and down the hill (WFC contour lattice).
      let gx = 0, gz = 0;
      const W = world.width, H = world.height, hh = world.heights;
      for (let y = Math.max(1, p.rect.y - 1); y <= Math.min(H - 2, p.rect.y + p.rect.h); y++)
        for (let x = Math.max(1, p.rect.x - 1); x <= Math.min(W - 2, p.rect.x + p.rect.w); x++) {
          gx += hh[y * W + x + 1] - hh[y * W + x - 1]; gz += hh[(y + 1) * W + x] - hh[(y - 1) * W + x];
        }
      const gl = Math.hypot(gx, gz);
      const out = gl > 1e-6 ? { x: -gx / gl, z: -gz / gl } : { x: 0, z: 1 };
      const yaw = +Math.atan2(out.x, out.z).toFixed(4);
      return { ...p, heights: hs, yaw, downhill: { x: +out.x.toFixed(4), z: +out.z.toFixed(4) }, world: plotWorld(world, p) }; // heights: m over the sea, row-major rect.w * rect.h (axis-aligned cells)
    }), harbor: world.harbor, villages: world.villages, stats: world.stats,
  };
}
