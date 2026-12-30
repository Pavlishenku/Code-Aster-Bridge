/**
 * Canvas drawing of the results viewer: structure, deformed shape, beam diagrams, face
 * isovalues, nodal force arrows, value labels and colour legend. 2D canvas, orthographic
 * projection, no WebGL: bar and plate models of bridges stay small.
 */
import type { FieldPayload, MeshPayload } from '../../../src/med/resultsTypes';
import { beamDisplacement, diagramDirection } from './core/beam';
import type { Chain } from './core/chain';
import { css, formatValue, niceTicks, rainbow } from './core/colors';
import type { Place } from './core/extremes';
import { beamValues, faceValues, nodeMotion, nodeValue } from './core/model';
import type { Beam, Face, Scene, ValuePoint } from './core/model';
import { projector } from './core/view';
import type { Camera, Projector } from './core/view';
import { withUnit } from './core/units';
import type { Unit } from './core/units';
import { add, scale } from './core/vec';
import type { Vec3 } from './core/vec';

export type Representation = 'deformed' | 'arrows' | 'colors' | 'diagram';
export type LabelMode = 'none' | 'extremes' | 'all';

export interface Theme {
  bg: string;
  fg: string;
  muted: string;
  accent: string;
  positive: string;
  negative: string;
  font: string;
}

export interface DrawState {
  scene: Scene;
  mesh: MeshPayload;
  cam: Camera;
  field?: FieldPayload;
  comp: number;
  representation: Representation;
  /** displacement field for the deformed shape, and its amplification */
  deform?: FieldPayload;
  deformScale: number;
  /** min and max over the steps, drawn instead of the current values */
  envelope?: { min: FieldPayload; max: FieldPayload };
  /** pixels for the largest value of a diagram or arrow */
  diagramPixels: number;
  /** largest absolute value of the component over all the steps: the scale of the
   * diagrams, the same at every step, below which a value is rounding noise */
  reference?: number;
  labels: LabelMode;
  showUndeformed: boolean;
  showAxes: boolean;
  showNodes: boolean;
  /** colour range of isovalues */
  range?: [number, number];
  /** unit of the values shown, the stored ones when absent */
  unit?: Unit;
  /** chain of the unfolded diagram */
  chain?: Chain;
  highlight?: Picked;
}

export type Picked = Place;

interface ScreenBeam {
  beam: Beam;
  pts: [number, number][];
}

export interface HitIndex {
  beams: ScreenBeam[];
  nodes: { node: number; x: number; y: number }[];
  faces: { face: Face; poly: [number, number][]; depth: number }[];
}

const SUBDIV_BEAM = 10;
/** relative size under which a value is taken for rounding noise of the solver */
const NOISE = 1e-9;
const SUBDIV_FACE = 6;

/** Largest absolute value of a component over the beams, faces or nodes drawn. */
export function maxAbs(
  st: Pick<DrawState, 'scene' | 'mesh' | 'comp'>,
  fields: FieldPayload[]
): number {
  let m = 0;
  for (const f of fields) {
    if (f.support === 'NODE') {
      for (const n of st.scene.usedNodes) {
        const v = nodeValue(f, n, st.comp);
        if (Number.isFinite(v)) {
          m = Math.max(m, Math.abs(v));
        }
      }
    } else {
      for (const b of st.scene.beams) {
        for (const p of beamValues(f, st.mesh, b, st.comp)) {
          m = Math.max(m, Math.abs(p.value));
        }
      }
      for (const fc of st.scene.faces) {
        for (const v of faceValues(f, fc, st.comp)) {
          if (Number.isFinite(v)) {
            m = Math.max(m, Math.abs(v));
          }
        }
      }
    }
  }
  return m;
}

/** Range of a component over the nodes (nodal field) or the faces (element field). */
export function valueRange(
  st: Pick<DrawState, 'scene' | 'mesh' | 'comp'>,
  f: FieldPayload
): [number, number] {
  let lo = Infinity;
  let hi = -Infinity;
  const take = (v: number) => {
    if (Number.isFinite(v)) {
      lo = Math.min(lo, v);
      hi = Math.max(hi, v);
    }
  };
  if (f.support === 'NODE') {
    st.scene.usedNodes.forEach((n) => take(nodeValue(f, n, st.comp)));
  } else {
    // element fields colour the faces only: the beams carry diagrams
    st.scene.faces.forEach((fc) => faceValues(f, fc, st.comp).forEach(take));
  }
  // a uniform value, up to rounding: one colour, not the whole scale
  const same = hi - lo <= 1e-9 * Math.max(Math.abs(lo), Math.abs(hi));
  return same ? [(lo + hi) / 2, (lo + hi) / 2] : [lo, hi];
}

function interp(points: ValuePoint[], s: number): number {
  if (!points.length) {
    return NaN;
  }
  if (s <= points[0].s) {
    return points[0].value;
  }
  for (let k = 1; k < points.length; k++) {
    if (s <= points[k].s) {
      const a = points[k - 1];
      const b = points[k];
      return a.value + ((b.value - a.value) * (s - a.s)) / Math.max(b.s - a.s, 1e-30);
    }
  }
  return points[points.length - 1].value;
}

/** Value of the current field at a picked place, for the tooltip and the evolution curve. */
export function valueAt(st: DrawState, field: FieldPayload, pick: Picked): number {
  switch (pick.kind) {
    case 'node':
      return nodeValue(field, pick.node, st.comp);
    case 'beam':
      return interp(beamValues(field, st.mesh, pick.beam, st.comp), pick.s);
    case 'face': {
      const v = faceValues(field, pick.face, st.comp).filter(Number.isFinite);
      return v.length ? v.reduce((a, b) => a + b, 0) / v.length : NaN;
    }
  }
}

class Labels {
  private boxes: [number, number, number, number][] = [];
  constructor(
    private ctx: CanvasRenderingContext2D,
    private theme: Theme
  ) {}
  put(text: string, x: number, y: number, color: string, force = false): void {
    const ctx = this.ctx;
    const w = ctx.measureText(text).width + 6;
    const h = 15;
    const box: [number, number, number, number] = [x - w / 2, y - h / 2, w, h];
    const overlaps = this.boxes.some(
      (b) =>
        box[0] < b[0] + b[2] &&
        b[0] < box[0] + box[2] &&
        box[1] < b[1] + b[3] &&
        b[1] < box[1] + box[3]
    );
    if (overlaps && !force) {
      return;
    }
    this.boxes.push(box);
    ctx.fillStyle = this.theme.bg;
    ctx.globalAlpha = 0.8;
    ctx.fillRect(box[0], box[1], box[2], box[3]);
    ctx.globalAlpha = 1;
    ctx.fillStyle = color;
    ctx.fillText(text, x, y + 0.5);
  }
}

function deformedPoint(st: DrawState, beam: Beam, s: number, P: Projector): [number, number] {
  const c = st.scene.coords;
  const base: Vec3 = add(
    c[beam.n1],
    scale([...c[beam.n2].map((v, k) => v - c[beam.n1][k])] as Vec3, s)
  );
  if (!st.deform || st.deformScale === 0) {
    const q = P.project(base);
    return [q[0], q[1]];
  }
  const m1 = nodeMotion(st.deform, beam.n1);
  const m2 = nodeMotion(st.deform, beam.n2);
  if (!m1 || !m2) {
    const q = P.project(base);
    return [q[0], q[1]];
  }
  const d = beamDisplacement(beam.axes, m1.u, m2.u, m1.r, m2.r, s);
  const q = P.project(add(base, scale(d, st.deformScale)));
  return [q[0], q[1]];
}

function deformedNode(st: DrawState, n: number): Vec3 {
  const p = st.scene.coords[n];
  if (!st.deform || st.deformScale === 0) {
    return p;
  }
  const m = nodeMotion(st.deform, n);
  return m ? add(p, scale(m.u, st.deformScale)) : p;
}

function drawFaces(
  ctx: CanvasRenderingContext2D,
  st: DrawState,
  P: Projector,
  theme: Theme,
  hits: HitIndex
): void {
  const colored =
    st.field &&
    (st.representation === 'colors' ||
      st.representation === 'diagram' ||
      st.representation === 'deformed');
  const [lo, hi] = st.range ?? [0, 1];
  const t = (v: number) => (hi > lo ? (v - lo) / (hi - lo) : 0.5);
  const items = st.scene.faces.map((face) => {
    const pts = face.nodes.map((n) => P.project(deformedNode(st, n)));
    const depth = pts.reduce((a, p) => a + p[2], 0) / pts.length;
    return { face, pts, depth };
  });
  items.sort((a, b) => b.depth - a.depth);
  for (const { face, pts, depth } of items) {
    const poly = pts.map((p) => [p[0], p[1]] as [number, number]);
    hits.faces.push({ face, poly, depth });
    const vals = colored ? faceValues(st.field!, face, st.comp) : [];
    if (vals.length >= 3 && vals.every(Number.isFinite)) {
      fillInterpolated(ctx, poly, vals.map(t));
    } else {
      ctx.fillStyle = theme.muted;
      ctx.globalAlpha = 0.18;
      ctx.beginPath();
      poly.forEach(([x, y], k) => (k ? ctx.lineTo(x, y) : ctx.moveTo(x, y)));
      ctx.closePath();
      ctx.fill();
      ctx.globalAlpha = 1;
    }
    ctx.strokeStyle = theme.muted;
    ctx.lineWidth = 0.6;
    ctx.beginPath();
    poly.forEach(([x, y], k) => (k ? ctx.lineTo(x, y) : ctx.moveTo(x, y)));
    ctx.closePath();
    ctx.stroke();
  }
}

/** Fills a triangle or quadrangle with a colour varying from its corner values (0..1). */
function fillInterpolated(
  ctx: CanvasRenderingContext2D,
  poly: [number, number][],
  ts: number[]
): void {
  const n = SUBDIV_FACE;
  const cell = (pts: [number, number][], tv: number) => {
    const col = css(rainbow(tv));
    ctx.fillStyle = col;
    ctx.strokeStyle = col;
    ctx.lineWidth = 0.6;
    ctx.beginPath();
    pts.forEach(([x, y], k) => (k ? ctx.lineTo(x, y) : ctx.moveTo(x, y)));
    ctx.closePath();
    ctx.fill();
    ctx.stroke();
  };
  if (poly.length === 4) {
    const at = (u: number, v: number): [number, number, number] => {
      const w = [(1 - u) * (1 - v), u * (1 - v), u * v, (1 - u) * v];
      return [
        w.reduce((a, wk, k) => a + wk * poly[k][0], 0),
        w.reduce((a, wk, k) => a + wk * poly[k][1], 0),
        w.reduce((a, wk, k) => a + wk * ts[k], 0),
      ];
    };
    for (let i = 0; i < n; i++) {
      for (let j = 0; j < n; j++) {
        const c = [
          at(i / n, j / n),
          at((i + 1) / n, j / n),
          at((i + 1) / n, (j + 1) / n),
          at(i / n, (j + 1) / n),
        ];
        const mid = at((i + 0.5) / n, (j + 0.5) / n);
        cell(
          c.map((p) => [p[0], p[1]] as [number, number]),
          mid[2]
        );
      }
    }
  } else {
    const at = (a: number, b: number): [number, number, number] => {
      const w = [1 - a - b, a, b];
      return [
        w.reduce((s, wk, k) => s + wk * poly[k][0], 0),
        w.reduce((s, wk, k) => s + wk * poly[k][1], 0),
        w.reduce((s, wk, k) => s + wk * ts[k], 0),
      ];
    };
    for (let i = 0; i < n; i++) {
      for (let j = 0; j < n - i; j++) {
        const tri = [at(i / n, j / n), at((i + 1) / n, j / n), at(i / n, (j + 1) / n)];
        cell(
          tri.map((p) => [p[0], p[1]] as [number, number]),
          (tri[0][2] + tri[1][2] + tri[2][2]) / 3
        );
        if (j < n - i - 1) {
          const tri2 = [
            at((i + 1) / n, j / n),
            at((i + 1) / n, (j + 1) / n),
            at(i / n, (j + 1) / n),
          ];
          cell(
            tri2.map((p) => [p[0], p[1]] as [number, number]),
            (tri2[0][2] + tri2[1][2] + tri2[2][2]) / 3
          );
        }
      }
    }
  }
}

function drawBeams(
  ctx: CanvasRenderingContext2D,
  st: DrawState,
  P: Projector,
  theme: Theme,
  hits: HitIndex
): void {
  const colorByNode =
    st.field && st.field.support === 'NODE' && st.representation === 'deformed' && st.range;
  const [lo, hi] = st.range ?? [0, 1];
  for (const beam of st.scene.beams) {
    const base: [number, number][] = [];
    for (let k = 0; k <= SUBDIV_BEAM; k++) {
      const s = k / SUBDIV_BEAM;
      const c = st.scene.coords;
      const q = P.project(
        add(c[beam.n1], scale([0, 1, 2].map((i) => c[beam.n2][i] - c[beam.n1][i]) as Vec3, s))
      );
      base.push([q[0], q[1]]);
    }
    hits.beams.push({ beam, pts: base });
    const deformed = st.deform && st.deformScale !== 0;
    if (deformed && st.showUndeformed) {
      ctx.strokeStyle = theme.muted;
      ctx.lineWidth = 1;
      ctx.setLineDash([4, 3]);
      ctx.beginPath();
      base.forEach(([x, y], k) => (k ? ctx.lineTo(x, y) : ctx.moveTo(x, y)));
      ctx.stroke();
      ctx.setLineDash([]);
    }
    const pts = deformed
      ? Array.from({ length: SUBDIV_BEAM + 1 }, (_, k) =>
          deformedPoint(st, beam, k / SUBDIV_BEAM, P)
        )
      : base;
    ctx.lineWidth = 2;
    if (colorByNode) {
      const a = nodeValue(st.field!, beam.n1, st.comp);
      const b = nodeValue(st.field!, beam.n2, st.comp);
      for (let k = 0; k < SUBDIV_BEAM; k++) {
        const v = a + ((b - a) * (k + 0.5)) / SUBDIV_BEAM;
        ctx.strokeStyle = Number.isFinite(v)
          ? css(rainbow(hi > lo ? (v - lo) / (hi - lo) : 0.5))
          : theme.fg;
        ctx.beginPath();
        ctx.moveTo(pts[k][0], pts[k][1]);
        ctx.lineTo(pts[k + 1][0], pts[k + 1][1]);
        ctx.stroke();
      }
    } else {
      ctx.strokeStyle = theme.fg;
      ctx.beginPath();
      pts.forEach(([x, y], k) => (k ? ctx.lineTo(x, y) : ctx.moveTo(x, y)));
      ctx.stroke();
    }
    if (st.showAxes) {
      drawTriad(ctx, st, beam, P);
    }
  }
}

function drawTriad(ctx: CanvasRenderingContext2D, st: DrawState, beam: Beam, P: Projector): void {
  const c = st.scene.coords;
  const mid: Vec3 = [0, 1, 2].map((k) => (c[beam.n1][k] + c[beam.n2][k]) / 2) as Vec3;
  const len = Math.min(beam.axes.length * 0.3, st.scene.size * 0.05);
  const o = P.project(mid);
  const axes: [Vec3, string][] = [
    [beam.axes.x, '#d04040'],
    [beam.axes.y, '#30a040'],
    [beam.axes.z, '#3060d0'],
  ];
  ctx.lineWidth = 1.5;
  for (const [v, col] of axes) {
    const e = P.project(add(mid, scale(v, len)));
    ctx.strokeStyle = col;
    ctx.beginPath();
    ctx.moveTo(o[0], o[1]);
    ctx.lineTo(e[0], e[1]);
    ctx.stroke();
  }
}

interface LabelCandidate {
  x: number;
  y: number;
  value: number;
}

function drawDiagrams(
  ctx: CanvasRenderingContext2D,
  st: DrawState,
  P: Projector,
  theme: Theme,
  labels: Labels
): void {
  const fields = st.envelope ? [st.envelope.max, st.envelope.min] : st.field ? [st.field] : [];
  const m = Math.max(st.reference ?? 0, maxAbs(st, fields));
  if (!(m > 0) || maxAbs(st, fields) <= NOISE * m) {
    return;
  }
  const compName = fields[0].components[st.comp];
  const k = st.diagramPixels / st.cam.zoom / m;
  const candidates: LabelCandidate[] = [];
  const c = st.scene.coords;
  for (const f of fields) {
    for (const beam of st.scene.beams) {
      const vals = beamValues(f, st.mesh, beam, st.comp);
      if (vals.length < 1) {
        continue;
      }
      const dir = diagramDirection(compName, beam.axes, P.basis.depth);
      const along = (s: number): Vec3 =>
        add(c[beam.n1], scale([0, 1, 2].map((i) => c[beam.n2][i] - c[beam.n1][i]) as Vec3, s));
      const pts =
        vals.length === 1
          ? [
              { s: 0, value: vals[0].value },
              { s: 1, value: vals[0].value },
            ]
          : vals;
      const base = pts.map((p) => P.project(along(p.s)));
      const tip = pts.map((p) => P.project(add(along(p.s), scale(dir, p.value * k))));
      // filled by sign, piece by piece between consecutive points
      for (let i = 0; i + 1 < pts.length; i++) {
        const mean = (pts[i].value + pts[i + 1].value) / 2;
        ctx.fillStyle = mean >= 0 ? theme.positive : theme.negative;
        ctx.globalAlpha = 0.22;
        ctx.beginPath();
        ctx.moveTo(base[i][0], base[i][1]);
        ctx.lineTo(tip[i][0], tip[i][1]);
        ctx.lineTo(tip[i + 1][0], tip[i + 1][1]);
        ctx.lineTo(base[i + 1][0], base[i + 1][1]);
        ctx.closePath();
        ctx.fill();
        ctx.globalAlpha = 1;
      }
      ctx.strokeStyle = st.envelope
        ? f === st.envelope.max
          ? theme.positive
          : theme.negative
        : theme.accent;
      ctx.lineWidth = 1.4;
      ctx.beginPath();
      tip.forEach(([x, y], i) => (i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)));
      ctx.stroke();
      ctx.lineWidth = 0.8;
      for (let i = 0; i < pts.length; i++) {
        ctx.beginPath();
        ctx.moveTo(base[i][0], base[i][1]);
        ctx.lineTo(tip[i][0], tip[i][1]);
        ctx.stroke();
      }
      pts.forEach((p, i) => {
        if (vals.length > 1 || i === 0) {
          candidates.push({ x: tip[i][0], y: tip[i][1], value: p.value });
        }
      });
    }
  }
  placeLabels(st, candidates, labels, theme, m);
}

function placeLabels(
  st: DrawState,
  cands: LabelCandidate[],
  labels: Labels,
  theme: Theme,
  m: number
): void {
  if (st.labels === 'none' || !cands.length) {
    return;
  }
  const color = (v: number) => (v >= 0 ? theme.positive : theme.negative);
  const show = (v: number) => formatValue(v * (st.unit?.factor ?? 1));
  if (st.labels === 'extremes') {
    const hi = cands.reduce((a, b) => (b.value > a.value ? b : a));
    const lo = cands.reduce((a, b) => (b.value < a.value ? b : a));
    if (hi.value > NOISE * m) {
      labels.put(show(hi.value), hi.x, hi.y - 9, color(hi.value), true);
    }
    if (lo !== hi && lo.value < -NOISE * m) {
      labels.put(show(lo.value), lo.x, lo.y + 9, color(lo.value), true);
    }
    return;
  }
  // the largest values first, so that they win the places
  [...cands]
    .filter((c) => Math.abs(c.value) > NOISE * m)
    .sort((a, b) => Math.abs(b.value) - Math.abs(a.value))
    .forEach((c) => labels.put(show(c.value), c.x, c.y - 9, color(c.value)));
}

function drawArrows(
  ctx: CanvasRenderingContext2D,
  st: DrawState,
  P: Projector,
  theme: Theme,
  labels: Labels
): void {
  const f = st.field!;
  const idx = ['DX', 'DY', 'DZ'].map((n) => f.components.indexOf(n));
  const vec = (n: number): Vec3 => idx.map((i) => (i < 0 ? 0 : nodeValue(f, n, i))) as Vec3;
  let m = 0;
  for (const n of st.scene.usedNodes) {
    const v = vec(n);
    if (v.every(Number.isFinite)) {
      m = Math.max(m, Math.hypot(...v));
    }
  }
  if (!(m > 0)) {
    return;
  }
  const cands: LabelCandidate[] = [];
  for (const n of st.scene.usedNodes) {
    const v = vec(n);
    const len = Math.hypot(...v);
    if (!v.every(Number.isFinite) || len < 1e-6 * m) {
      continue;
    }
    const p = st.scene.coords[n];
    const head = P.project(p);
    const tail = P.project(add(p, scale(v, -(st.diagramPixels / st.cam.zoom) / m)));
    ctx.strokeStyle = theme.accent;
    ctx.fillStyle = theme.accent;
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(tail[0], tail[1]);
    ctx.lineTo(head[0], head[1]);
    ctx.stroke();
    const a = Math.atan2(head[1] - tail[1], head[0] - tail[0]);
    ctx.beginPath();
    ctx.moveTo(head[0], head[1]);
    ctx.lineTo(head[0] - 9 * Math.cos(a - 0.4), head[1] - 9 * Math.sin(a - 0.4));
    ctx.lineTo(head[0] - 9 * Math.cos(a + 0.4), head[1] - 9 * Math.sin(a + 0.4));
    ctx.closePath();
    ctx.fill();
    const value = nodeValue(f, n, st.comp);
    if (Number.isFinite(value)) {
      cands.push({ x: tail[0], y: tail[1], value });
    }
  }
  placeLabels(st, cands, labels, theme, Math.max(...cands.map((c) => Math.abs(c.value)), 0));
}

function drawNodeLabels(st: DrawState, P: Projector, labels: Labels, theme: Theme): void {
  if (!st.field || st.field.support !== 'NODE' || st.labels === 'none') {
    return;
  }
  const cands: LabelCandidate[] = [];
  for (const n of st.scene.usedNodes) {
    const v = nodeValue(st.field, n, st.comp);
    if (Number.isFinite(v)) {
      const q = P.project(deformedNode(st, n));
      cands.push({ x: q[0], y: q[1], value: v });
    }
  }
  placeLabels(st, cands, labels, theme, Math.max(...cands.map((c) => Math.abs(c.value)), 0));
}

function drawLegend(ctx: CanvasRenderingContext2D, st: DrawState, w: number, theme: Theme): void {
  if (!st.range || !st.field) {
    return;
  }
  const unit = st.unit ?? { label: '', factor: 1 };
  const [lo, hi] = st.range.map((v) => v * unit.factor);
  if (!Number.isFinite(lo) || !Number.isFinite(hi)) {
    return;
  }
  const ticks = hi > lo ? niceTicks(lo, hi, 6) : [lo];
  const title = withUnit(st.field.components[st.comp], unit);
  const labelWidth = Math.max(...ticks.map((t) => ctx.measureText(formatValue(t)).width));
  const x = w - Math.max(labelWidth + 22, ctx.measureText(title).width) - 12;
  const y0 = 40;
  const h = 200;
  for (let i = 0; i < h; i++) {
    ctx.fillStyle = css(rainbow(1 - i / h));
    ctx.fillRect(x, y0 + i, 14, 1.5);
  }
  ctx.strokeStyle = theme.muted;
  ctx.strokeRect(x, y0, 14, h);
  ctx.fillStyle = theme.fg;
  ctx.textAlign = 'left';
  ctx.fillText(title, x, y0 - 14);
  for (const t of ticks) {
    const y = hi > lo ? y0 + h * (1 - (t - lo) / (hi - lo)) : y0 + h / 2;
    ctx.fillText(formatValue(t), x + 18, y);
  }
  ctx.textAlign = 'center';
}

/** The chain of the unfolded diagram: its bars, and an arrow from its start. */
function drawChain(ctx: CanvasRenderingContext2D, st: DrawState, P: Projector, theme: Theme): void {
  if (!st.chain?.links.length) {
    return;
  }
  const pts = st.chain.nodes.map((n) => P.project(st.scene.coords[n]));
  ctx.strokeStyle = ctx.fillStyle = theme.accent;
  ctx.globalAlpha = 0.35;
  ctx.lineWidth = 8;
  ctx.lineJoin = 'round';
  ctx.beginPath();
  pts.forEach((p, i) => (i ? ctx.lineTo(p[0], p[1]) : ctx.moveTo(p[0], p[1])));
  ctx.stroke();
  ctx.globalAlpha = 1;
  const [a, b] = pts;
  ctx.beginPath();
  ctx.arc(a[0], a[1], 5, 0, 2 * Math.PI);
  ctx.fill();
  const l = Math.hypot(b[0] - a[0], b[1] - a[1]);
  if (l > 12) {
    const [ux, uy] = [(b[0] - a[0]) / l, (b[1] - a[1]) / l];
    const [x, y] = [a[0] + ux * Math.min(28, l), a[1] + uy * Math.min(28, l)];
    ctx.beginPath();
    ctx.moveTo(x, y);
    ctx.lineTo(x - 12 * ux + 6 * uy, y - 12 * uy - 6 * ux);
    ctx.lineTo(x - 12 * ux - 6 * uy, y - 12 * uy + 6 * ux);
    ctx.closePath();
    ctx.fill();
  }
}

function drawHighlight(
  ctx: CanvasRenderingContext2D,
  st: DrawState,
  P: Projector,
  theme: Theme
): void {
  const h = st.highlight;
  if (!h) {
    return;
  }
  ctx.strokeStyle = theme.accent;
  ctx.fillStyle = theme.accent;
  ctx.lineWidth = 4;
  ctx.globalAlpha = 0.6;
  if (h.kind === 'beam') {
    const c = st.scene.coords;
    const a = P.project(c[h.beam.n1]);
    const b = P.project(c[h.beam.n2]);
    ctx.beginPath();
    ctx.moveTo(a[0], a[1]);
    ctx.lineTo(b[0], b[1]);
    ctx.stroke();
    const q = P.project(
      add(c[h.beam.n1], scale([0, 1, 2].map((i) => c[h.beam.n2][i] - c[h.beam.n1][i]) as Vec3, h.s))
    );
    ctx.beginPath();
    ctx.arc(q[0], q[1], 4, 0, 2 * Math.PI);
    ctx.fill();
  } else if (h.kind === 'node') {
    const q = P.project(deformedNode(st, h.node));
    ctx.beginPath();
    ctx.arc(q[0], q[1], 6, 0, 2 * Math.PI);
    ctx.fill();
  } else {
    ctx.beginPath();
    h.face.nodes.forEach((n, k) => {
      const q = P.project(deformedNode(st, n));
      if (k) {
        ctx.lineTo(q[0], q[1]);
      } else {
        ctx.moveTo(q[0], q[1]);
      }
    });
    ctx.closePath();
    ctx.stroke();
  }
  ctx.globalAlpha = 1;
}

export function draw(
  ctx: CanvasRenderingContext2D,
  w: number,
  h: number,
  st: DrawState,
  theme: Theme
): HitIndex {
  const P = projector(st.cam, w, h);
  const hits: HitIndex = { beams: [], nodes: [], faces: [] };
  ctx.fillStyle = theme.bg;
  ctx.fillRect(0, 0, w, h);
  ctx.font = theme.font;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  const labels = new Labels(ctx, theme);
  drawFaces(ctx, st, P, theme, hits);
  drawChain(ctx, st, P, theme);
  drawBeams(ctx, st, P, theme, hits);
  for (const n of st.scene.usedNodes) {
    const q = P.project(deformedNode(st, n));
    hits.nodes.push({ node: n, x: q[0], y: q[1] });
    if (st.showNodes) {
      ctx.fillStyle = theme.fg;
      ctx.fillRect(q[0] - 1.5, q[1] - 1.5, 3, 3);
    }
  }
  if (st.field) {
    if (st.representation === 'diagram') {
      drawDiagrams(ctx, st, P, theme, labels);
    } else if (st.representation === 'arrows') {
      drawArrows(ctx, st, P, theme, labels);
    } else {
      drawNodeLabels(st, P, labels, theme);
    }
  }
  drawHighlight(ctx, st, P, theme);
  if (st.representation !== 'arrows') {
    drawLegend(ctx, st, w, theme);
  }
  return hits;
}

function distToSegment(
  px: number,
  py: number,
  a: [number, number],
  b: [number, number]
): [number, number] {
  const dx = b[0] - a[0];
  const dy = b[1] - a[1];
  const l2 = dx * dx + dy * dy;
  const t = l2 > 0 ? Math.min(1, Math.max(0, ((px - a[0]) * dx + (py - a[1]) * dy) / l2)) : 0;
  return [Math.hypot(px - a[0] - t * dx, py - a[1] - t * dy), t];
}

function inside(px: number, py: number, poly: [number, number][]): boolean {
  let c = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [xi, yi] = poly[i];
    const [xj, yj] = poly[j];
    if (yi > py !== yj > py && px < ((xj - xi) * (py - yi)) / (yj - yi) + xi) {
      c = !c;
    }
  }
  return c;
}

/**
 * What lies under the mouse: a node (when `nodes`, for a nodal field), else a beam with
 * the abscissa, else a face.
 */
export function pick(
  hits: HitIndex,
  x: number,
  y: number,
  nodes = true,
  tol = 7
): Picked | undefined {
  let best: { d: number; p: Picked } | undefined;
  for (const n of nodes ? hits.nodes : []) {
    const d = Math.hypot(n.x - x, n.y - y);
    if (d <= tol && (!best || d < best.d)) {
      best = { d, p: { kind: 'node', node: n.node } };
    }
  }
  if (best) {
    return best.p;
  }
  for (const b of hits.beams) {
    for (let k = 0; k + 1 < b.pts.length; k++) {
      const [d, t] = distToSegment(x, y, b.pts[k], b.pts[k + 1]);
      if (d <= tol && (!best || d < best.d)) {
        best = { d, p: { kind: 'beam', beam: b.beam, s: (k + t) / (b.pts.length - 1) } };
      }
    }
  }
  if (best) {
    return best.p;
  }
  // the nearest face containing the point (faces are stored far to near)
  for (let i = hits.faces.length - 1; i >= 0; i--) {
    if (inside(x, y, hits.faces[i].poly)) {
      return { kind: 'face', face: hits.faces[i].face };
    }
  }
  return undefined;
}

/** Evolution curve of the picked value over the steps (influence line, time history). */
export function drawSeries(
  ctx: CanvasRenderingContext2D,
  w: number,
  h: number,
  xs: number[],
  ys: number[],
  current: number,
  title: string,
  theme: Theme
): void {
  ctx.fillStyle = theme.bg;
  ctx.fillRect(0, 0, w, h);
  ctx.font = theme.font;
  ctx.fillStyle = theme.fg;
  ctx.textBaseline = 'middle';
  ctx.textAlign = 'left';
  ctx.fillText(title, 8, 10);
  const ok = xs.map((_, i) => i).filter((i) => Number.isFinite(ys[i]) && Number.isFinite(xs[i]));
  if (ok.length < 1) {
    return;
  }
  const x0 = Math.min(...ok.map((i) => xs[i]));
  const x1 = Math.max(...ok.map((i) => xs[i]));
  const y0 = Math.min(0, ...ok.map((i) => ys[i]));
  const y1 = Math.max(0, ...ok.map((i) => ys[i]));
  const L = 70;
  const R = 16;
  const T = 24;
  const B = 22;
  const sx = (v: number) => L + ((v - x0) / (x1 - x0 || 1)) * (w - L - R);
  const sy = (v: number) => h - B - ((v - y0) / (y1 - y0 || 1)) * (h - T - B);
  ctx.strokeStyle = theme.muted;
  ctx.lineWidth = 1;
  ctx.beginPath();
  ctx.moveTo(L, sy(0));
  ctx.lineTo(w - R, sy(0));
  ctx.moveTo(L, T);
  ctx.lineTo(L, h - B);
  ctx.stroke();
  ctx.fillStyle = theme.muted;
  ctx.textAlign = 'right';
  for (const t of niceTicks(y0, y1, 4)) {
    ctx.fillText(formatValue(t), L - 4, sy(t));
  }
  ctx.textAlign = 'center';
  for (const t of niceTicks(x0, x1, 8)) {
    ctx.fillText(formatValue(t), sx(t), h - B / 2);
  }
  ctx.strokeStyle = theme.accent;
  ctx.lineWidth = 1.5;
  ctx.beginPath();
  ok.forEach((i, k) => (k ? ctx.lineTo(sx(xs[i]), sy(ys[i])) : ctx.moveTo(sx(xs[i]), sy(ys[i]))));
  ctx.stroke();
  if (Number.isFinite(ys[current])) {
    ctx.fillStyle = theme.accent;
    ctx.beginPath();
    ctx.arc(sx(xs[current]), sy(ys[current]), 4, 0, 2 * Math.PI);
    ctx.fill();
  }
}

export type { ScreenBeam };
