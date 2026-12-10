#!/usr/bin/env node
/* RailForge Pro — toolbar icon generator.
 * Zero-dependency: draws the two toolbar glyphs programmatically,
 * anti-aliased by 8x supersampling, and writes PNGs via node:zlib.
 * Outputs (skipping anything already valid):
 *   railforge/assets/railforge_open_{16,24}.png
 *   railforge/assets/railforge_prepare_{16,24}.png
 */
'use strict';

import zlib from 'node:zlib';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const ASSETS = path.join(ROOT, 'railforge', 'assets');
fs.mkdirSync(ASSETS, { recursive: true });

/* ---------------- PNG writer (RGBA 8-bit, filter 0 rows) ---------------- */

const CRC_TABLE = (() => {
  const t = new Int32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    t[n] = c;
  }
  return t;
})();

function crc32(buf) {
  let c = -1;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ -1) >>> 0;
}

function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const body = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body), 0);
  return Buffer.concat([len, body, crc]);
}

function encodePNG(width, height, rgba) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;  // bit depth
  ihdr[9] = 6;  // color type RGBA
  const raw = Buffer.alloc((width * 4 + 1) * height);
  for (let y = 0; y < height; y++) {
    raw[y * (width * 4 + 1)] = 0; // filter: none
    rgba.copy(raw, y * (width * 4 + 1) + 1, y * width * 4, (y + 1) * width * 4);
  }
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0))
  ]);
}

/* ---------------- small math kit ---------------- */

const V = (x, y) => [x, y];
const sub = (a, b) => [a[0] - b[0], a[1] - b[1]];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1];
const len = (a) => Math.hypot(a[0], a[1]);
const lerp = (a, b, t) => a + (b - a) * t;
const mix3 = (a, b, t) => [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t)];
const clamp01 = (v) => v < 0 ? 0 : v > 1 ? 1 : v;

const CYAN = [34, 211, 238];    // #22d3ee
const VIOLET = [139, 92, 246];  // #8b5cf6
const STEEL_L = [226, 232, 240]; // #e2e8f0
const STEEL_D = [136, 146, 160]; // #8892a0

/* signed distance helpers ---------------------------------------------- */

function sdRoundRect(px, py, cx, cy, hx, hy, r) {
  const qx = Math.abs(px - cx) - (hx - r);
  const qy = Math.abs(py - cy) - (hy - r);
  const ax = Math.max(qx, 0), ay = Math.max(qy, 0);
  return Math.hypot(ax, ay) + Math.min(Math.max(qx, qy), 0) - r;
}

/** Sample a cubic bezier into points. */
function cubic(p0, c1, c2, p1, n = 32) {
  const pts = [];
  for (let i = 0; i <= n; i++) {
    const t = i / n, mt = 1 - t;
    const a = mt * mt * mt, b = 3 * mt * mt * t, c = 3 * mt * t * t, d = t * t * t;
    pts.push(V(
      a * p0[0] + b * c1[0] + c * c2[0] + d * p1[0],
      a * p0[1] + b * c1[1] + c * c2[1] + d * p1[1]
    ));
  }
  return pts;
}

/** Distance + normalized parameter t for a sampled polyline stroke. */
function makePolyline(pts) {
  return function at(px, py) {
    let best = 1e9, bestT = 0;
    for (let i = 0; i < pts.length - 1; i++) {
      const p0 = pts[i], p1 = pts[i + 1], d = sub(p1, p0), L2 = dot(d, d);
      let t = L2 > 0 ? clamp01(dot(sub([px, py], p0), d) / L2) : 0;
      const cx = p0[0] + d[0] * t, cy = p0[1] + d[1] * t;
      const dist = Math.hypot(px - cx, py - cy);
      if (dist < best) { best = dist; bestT = (i + t) / (pts.length - 1); }
    }
    return [best, bestT];
  };
}

function sdSeg(px, py, a, b) {
  const d = sub(b, a), L2 = dot(d, d);
  const t = L2 > 0 ? clamp01(dot(sub([px, py], a), d) / L2) : 0;
  return Math.hypot(px - (a[0] + d[0] * t), py - (a[1] + d[1] * t));
}

function pointInPoly(px, py, poly) {
  let inside = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const xi = poly[i][0], yi = poly[i][1], xj = poly[j][0], yj = poly[j][1];
    if ((yi > py) !== (yj > py) && px < (xj - xi) * (py - yi) / (yj - yi) + xi) inside = !inside;
  }
  return inside;
}

/* ---------------- painter compositing ---------------- */

function paint(commands, out, ss) {
  const N = out.size, SS = ss, W = N * SS;
  const uPerPx = 32 / W;         // drawing-space units per supersample px
  const aa = uPerPx * 1.6;       // ~1.6 supersample px of AA
  const canvas = new Float64Array(W * W * 4);

  for (let yy = 0; yy < W; yy++) {
    for (let xx = 0; xx < W; xx++) {
      const u = (xx + 0.5) * uPerPx;
      const v = (yy + 0.5) * uPerPx;
      for (const c of commands) {
        const [dist, t] = c.measure(u, v);
        let cov = 0;
        if (c.mode === 'fill') cov = clamp01(0.5 - dist / aa);
        else cov = clamp01(0.5 - (Math.abs(dist) - c.half / 2) / aa);
        if (cov <= 0.001) continue;
        const [r, g, b, a] = c.color(u, v, t);
        const idx = (yy * W + xx) * 4;
        const srcA = a * cov, dstA = canvas[idx + 3];
        const outA = srcA + dstA * (1 - srcA);
        if (outA <= 0) continue;
        canvas[idx] = (r * srcA + canvas[idx] * dstA * (1 - srcA)) / outA;
        canvas[idx + 1] = (g * srcA + canvas[idx + 1] * dstA * (1 - srcA)) / outA;
        canvas[idx + 2] = (b * srcA + canvas[idx + 2] * dstA * (1 - srcA)) / outA;
        canvas[idx + 3] = outA;
      }
    }
  }

  // box-downsample SSxSS
  const rgba = Buffer.alloc(N * N * 4);
  for (let y = 0; y < N; y++) {
    for (let x = 0; x < N; x++) {
      let r = 0, g = 0, b = 0, a = 0;
      for (let sy = 0; sy < SS; sy++)
        for (let sx = 0; sx < SS; sx++) {
          const i = ((y * SS + sy) * W + (x * SS + sx)) * 4;
          r += canvas[i]; g += canvas[i + 1]; b += canvas[i + 2]; a += canvas[i + 3];
        }
      const n = SS * SS, k = (y * N + x) * 4;
      rgba[k] = Math.round(r / n);
      rgba[k + 1] = Math.round(g / n);
      rgba[k + 2] = Math.round(b / n);
      // canvas alpha channel is 0..1 float; RGB channels are 0..255
      rgba[k + 3] = Math.round((a / n) * 255);
    }
  }
  fs.writeFileSync(out.file, encodePNG(N, N, rgba));
}

const solid = (rgb) => [rgb[0], rgb[1], rgb[2], 1];

/* ---------------- shared background ---------------- */

function plate() {
  return [
    { // plate fill with a whisper of vertical depth
      measure: (u, v) => [sdRoundRect(u, v, 16, 16, 15.5, 15.5, 7.5), 0],
      mode: 'fill', half: 0,
      color: (u, v) => {
        const t = clamp01((v - 1) / 30);
        return [...mix3([26, 31, 40], [17, 21, 27], t), 1];
      }
    },
    { // border ring
      measure: (u, v) => [sdRoundRect(u, v, 16, 16, 14.9, 14.9, 7.1), 0],
      mode: 'ring', half: 1.1,
      color: () => solid([52, 60, 73])
    }
  ];
}

/* ---------------- ICON: railforge_open (forge a railing) ---------------- */

function openCommands() {
  const railA = makePolyline(
    cubic(V(5.5, 24), V(10, 24), V(13, 20.5), V(17.5, 17), 40)
      .slice(0, -1)
      .concat(cubic(V(17.5, 17), V(22, 13.5), V(25.5, 11.5), V(26.5, 8), 40)));
  const railB = makePolyline(
    cubic(V(4.5, 18.6), V(10.5, 18.6), V(13.5, 15.4), V(18.5, 12.2), 40)
      .slice(0, -1)
      .concat(cubic(V(18.5, 12.2), V(23.5, 9), V(26, 8.6), V(27.5, 5.8), 40)));

  const cmd = plate();

  // posts (etch into plate first)
  for (const [a, b] of [[V(7, 19.6), V(7, 25)], [V(14.5, 18), V(14.5, 23.4)], [V(22, 13.4), V(22, 20.5)]]) {
    cmd.push({
      measure: (u, v) => [sdSeg(u, v, a, b), 0], mode: 'ring', half: 2.1,
      color: (u, v) => {
        const t = clamp01((v - a[1]) / (b[1] - a[1]));
        return [...mix3(STEEL_L, STEEL_D, t), 1];
      }
    });
  }

  // two rail curves, gradient along length
  for (const [pline, width] of [[railB, 1.7], [railA, 2.3]]) {
    cmd.push({
      measure: (u, v) => pline(u, v), mode: 'ring', half: width,
      color: (_u, _v, t) => {
        const [r, g, b] = mix3(CYAN, VIOLET, clamp01(t));
        return [r, g, b, 1];
      }
    });
  }

  // bright end-caps on the main rail (forge tip)
  cmd.push({
    measure: (u, v) => [Math.hypot(u - 26.5, v - 8), 0], mode: 'fill', half: 0,
    color: () => solid([224, 250, 255])
  });

  return cmd;
}

/* ---------------- ICON: railforge_prepare (component forge) ---------------- */

function prepareCommands() {
  const cmd = plate();

  // gradient rail sweeping above the cube
  const rail = makePolyline(
    cubic(V(3.5, 19.5), V(8.5, 19.5), V(11.5, 16.3), V(16, 13.4), 40)
      .slice(0, -1)
      .concat(cubic(V(16, 13.4), V(20.5, 10.5), V(26, 8.6), V(28.5, 5.6), 40)));
  cmd.push({
    measure: (u, v) => rail(u, v), mode: 'ring', half: 2.0,
    color: (_u, _v, t) => {
      const [r, g, b] = mix3(CYAN, VIOLET, clamp01(t));
      return [r, g, b, 1];
    }
  });

  // iso cube — component being prepared
  const T = V(16, 12.6), R = V(22.9, 16.8), Bo = V(16, 21), L = V(9.1, 16.8);
  const BL = V(9.1, 24.6), BR = V(22.9, 24.6), Bm = V(16, 28.8);

  const face = (poly, rgb) => ({
    measure: (u, v) => [pointInPoly(u, v, poly) ? 0 : 1, 0], mode: 'fill', half: 0,
    color: () => solid(rgb)
  });
  const edges = [
    [T, R], [R, Bo], [Bo, L], [L, T],   // top diamond
    [L, BL], [R, BR],                   // side verticals
    [BL, Bm], [Bm, BR],                 // bottom
    [Bo, Bm]                            // middle vertical
  ].map(([a, b]) => ({
    measure: (u, v) => [sdSeg(u, v, a, b), 0], mode: 'ring', half: 1.15,
    color: () => solid([222, 229, 238])
  }));

  // face shading: top lit, left mid, right dark (subtle steel-blue cast)
  cmd.push(face([T, R, Bo, L], [168, 200, 214]));
  cmd.push(face([L, Bo, Bm, BL], [108, 120, 136]));
  cmd.push(face([R, BR, Bm, Bo], [76, 84, 96]));
  cmd.push(...edges);

  // cyan "+" spark: "add component"
  cmd.push({
    measure: (u, v) => [
      Math.min(sdSeg(u, v, V(26.6, 6.9), V(26.6, 11.1)),
               sdSeg(u, v, V(24.5, 9), V(28.7, 9))), 0
    ], mode: 'ring', half: 1.3,
    color: () => solid(CYAN)
  });

  return cmd;
}

/* ---------------- emit all four ---------------- */

const jobs = [
  { name: 'railforge_open', size: 16, ss: 12, commands: openCommands },
  { name: 'railforge_open', size: 24, ss: 10, commands: openCommands },
  { name: 'railforge_prepare', size: 16, ss: 12, commands: prepareCommands },
  { name: 'railforge_prepare', size: 24, ss: 10, commands: prepareCommands }
];

for (const j of jobs) {
  const file = path.join(ASSETS, `${j.name}_${j.size}.png`);
  paint(j.commands(), { size: j.size, file }, j.ss);
  const kb = (fs.statSync(file).size / 1024).toFixed(1);
  console.log(`wrote ${path.relative(ROOT, file)} (${kb} KB)`);
}
