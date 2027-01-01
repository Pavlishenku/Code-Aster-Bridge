/**
 * SVG drawing of an unfolded diagram: the same picture on the screen, in the .svg file and
 * in the report. No DOM here, a string only.
 */
import { formatValue, niceTicks } from './colors';
import { plotsDownwards } from './profile';
import type { ProfilePiece } from './profile';
import type { Chain } from './chain';

export interface PlotTheme {
  bg: string;
  fg: string;
  muted: string;
  grid: string;
  line: string;
  positive: string;
  negative: string;
  fontFamily: string;
}

/** Colours of the exported pictures and of the report: dark ink on white. */
export const PAPER: PlotTheme = {
  bg: '#ffffff',
  fg: '#1f2328',
  muted: '#59636e',
  grid: '#e4e7eb',
  line: '#1f4e8c',
  positive: '#3a7fd5',
  negative: '#d5503a',
  fontFamily: 'Segoe UI, Helvetica, Arial, sans-serif',
};

export interface PlotOptions {
  width: number;
  height: number;
  title: string;
  /** second line, muted: convention, case */
  subtitle?: string;
  component: string;
  /** one profile, or the maximum then the minimum of an envelope */
  series: ProfilePiece[][];
  chain: Chain;
  factor?: number;
  yLabel: string;
  xLabel: string;
  /** title of the row of node numbers */
  nodeLabel?: string;
  /** decimal comma, for a text in French */
  decimalComma?: boolean;
  theme: PlotTheme;
}

export interface Plot {
  svg: string;
  /** plot area in pixels, for the read-out */
  left: number;
  right: number;
  top: number;
  bottom: number;
  /** pixel ordinate of a displayed value */
  toY(value: number): number;
}

export function escapeXml(text: string): string {
  return text.replace(
    /[&<>"']/g,
    (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]!
  );
}

const CHAR = 6.7; // mean width of a character at 12 px
const n = (v: number) => String(Math.round(v * 100) / 100);

export function renderProfile(o: PlotOptions): Plot {
  const { width: w, height: h, theme: t, factor = 1 } = o;
  const num = (v: number) => (o.decimalComma ? formatValue(v).replace('.', ',') : formatValue(v));
  const values = o.series.flatMap((s) => s.flatMap((p) => p.points.map((q) => q.value * factor)));
  let lo = Math.min(0, ...minMax(values));
  let hi = Math.max(0, ...minMax(values));
  if (!(hi > lo)) {
    lo = -1;
    hi = 1;
  }
  const down = plotsDownwards(o.component);
  const yTicks = niceTicks(lo, hi, Math.max(3, Math.floor(h / 60)));
  const wide = Math.max(...yTicks.map((v) => num(v).length)) * CHAR;
  const left = Math.round(Math.max(48, wide + 30));
  const right = w - 24;
  const top = o.subtitle ? 52 : 36;
  const bottom = h - 52;
  // room for the labels of the extremes
  const y0 = top + 28;
  const y1 = bottom - 18;
  const X = (x: number) => left + (x / (o.chain.length || 1)) * (right - left);
  const Y = (v: number) => {
    const f = (v - lo) / (hi - lo);
    return down ? y0 + f * (y1 - y0) : y1 - f * (y1 - y0);
  };
  const out: string[] = [];
  const text = (x: number, y: number, s: string, extra = '', fill = t.fg) =>
    out.push(`<text x="${n(x)}" y="${n(y)}" fill="${fill}" ${extra}>${escapeXml(s)}</text>`);
  const line = (x1: number, y1_: number, x2: number, y2: number, stroke: string, extra = '') =>
    out.push(
      `<line x1="${n(x1)}" y1="${n(y1_)}" x2="${n(x2)}" y2="${n(y2)}" stroke="${stroke}" ${extra}/>`
    );
  out.push(
    `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" ` +
      `font-family="${escapeXml(t.fontFamily)}" font-size="12" role="img" aria-label="${escapeXml(o.title)}">`,
    `<rect width="${w}" height="${h}" fill="${t.bg}"/>`
  );
  text(left, 18, o.title, 'font-weight="600"');
  if (o.subtitle) {
    text(left, 35, o.subtitle, '', t.muted);
  }
  // grid and axes
  for (const v of yTicks) {
    line(left, Y(v), right, Y(v), t.grid);
    text(left - 6, Y(v) + 4, num(v), 'text-anchor="end"', t.muted);
  }
  text(
    0,
    0,
    o.yLabel + (down ? ' ↓' : ''),
    `text-anchor="middle" transform="translate(12 ${n((top + bottom) / 2)}) rotate(-90)"`
  );
  for (const v of niceTicks(0, o.chain.length, Math.max(3, Math.floor((right - left) / 90)))) {
    line(X(v), bottom, X(v), bottom + 4, t.muted);
    text(X(v), bottom + 17, num(v), 'text-anchor="middle"', t.muted);
  }
  line(left, bottom, right, bottom, t.muted);
  text((left + right) / 2, h - 6, o.xLabel, 'text-anchor="middle"');
  // the bars: a mark at each node of the baseline, its number where there is room
  let free = -Infinity;
  text(left - 6, top + 8, o.nodeLabel ?? 'node', 'text-anchor="end" font-size="10"', t.muted);
  o.chain.nodes.forEach((node, i) => {
    const link = o.chain.links[i];
    const x = X(link ? link.start : o.chain.length);
    const label = `#${node + 1}`;
    line(x, Y(0) - 3, x, Y(0) + 3, t.fg);
    const half = (label.length * CHAR) / 2;
    const last = i === o.chain.nodes.length - 1;
    if (x - half > free && (last || x + half < right - half)) {
      line(x, top, x, top + 3, t.muted);
      text(x, top - 3, label, 'text-anchor="middle" font-size="10"', t.muted);
      free = x + half + 4;
    }
  });
  // washes, then lines
  const envelope = o.series.length > 1;
  o.series.forEach((pieces, k) => {
    const paint: Record<1 | -1, string[]> = { 1: [], [-1]: [] };
    for (const { points } of pieces) {
      for (let i = 0; i + 1 < points.length; i++) {
        wash(points[i], points[i + 1], paint);
      }
    }
    for (const sign of [1, -1] as const) {
      const color = envelope
        ? k === 0
          ? t.positive
          : t.negative
        : sign > 0
          ? t.positive
          : t.negative;
      if (paint[sign].length) {
        const opacity = envelope ? 0.1 : 0.18;
        out.push(`<path d="${paint[sign].join('')}" fill="${color}" fill-opacity="${opacity}"/>`);
      }
    }
  });
  line(left, Y(0), right, Y(0), t.fg, 'stroke-width="1"');
  o.series.forEach((pieces, k) => {
    const color = envelope ? (k === 0 ? t.positive : t.negative) : t.line;
    let d = '';
    let end: { x: number; y: number } | undefined;
    for (const { points } of pieces) {
      points.forEach((p, i) => {
        const x = X(p.x);
        const y = Y(p.value * factor);
        // the jump at a node is drawn when the two bars meet there
        const joined = i > 0 || (end && Math.abs(end.x - x) < 0.01);
        d += `${joined ? 'L' : 'M'}${n(x)} ${n(y)}`;
        end = { x, y };
      });
    }
    out.push(
      `<path d="${d}" fill="none" stroke="${color}" stroke-width="2" stroke-linejoin="round"/>`
    );
  });
  // extremes, one label each
  const used: { x: number; y: number }[] = [];
  const extreme = (pieces: ProfilePiece[], sign: 1 | -1, color: string) => {
    const all = pieces.flatMap((p) => p.points);
    if (!all.length) {
      return;
    }
    const p = all.reduce((a, b) => (sign * b.value > sign * a.value ? b : a));
    const v = p.value * factor;
    if (Math.abs(v) <= 1e-9 * Math.max(-lo, hi)) {
      return;
    }
    const label = num(v);
    const half = (label.length * CHAR) / 2;
    const x = Math.min(right - half, Math.max(left + half, X(p.x)));
    const outward = v >= 0 !== down ? -1 : 1;
    const y = Y(v) + (outward < 0 ? -8 : 16);
    out.push(
      `<circle cx="${n(X(p.x))}" cy="${n(Y(v))}" r="4" fill="${color}" stroke="${t.bg}" stroke-width="2"/>`
    );
    if (!used.some((q) => Math.abs(q.x - x) < 2 * half && Math.abs(q.y - y) < 13)) {
      text(x, y, label, 'text-anchor="middle" font-weight="600"');
      used.push({ x, y });
    }
  };
  if (envelope) {
    extreme(o.series[0], 1, t.positive);
    extreme(o.series[1], -1, t.negative);
    ['max', 'min'].forEach((name, k) => {
      const x = right - 130 + 70 * k;
      line(x, 14, x + 18, 14, k ? t.negative : t.positive, 'stroke-width="2"');
      text(x + 23, 18, name);
    });
  } else {
    extreme(o.series[0], 1, t.positive);
    extreme(o.series[0], -1, t.negative);
  }
  out.push('</svg>');
  return { svg: out.join('\n'), left, right, top, bottom, toY: Y };

  /** Area between a segment and the baseline, cut where the value changes sign. */
  function wash(
    a: { x: number; value: number },
    b: { x: number; value: number },
    paint: Record<1 | -1, string[]>
  ) {
    const area = (xa: number, va: number, xb: number, vb: number) => {
      const zero = n(Y(0));
      paint[va + vb >= 0 ? 1 : -1].push(
        `M${n(X(xa))} ${zero}L${n(X(xa))} ${n(Y(va * factor))}` +
          `L${n(X(xb))} ${n(Y(vb * factor))}L${n(X(xb))} ${zero}Z`
      );
    };
    if (a.value * b.value < 0) {
      const x = a.x + ((b.x - a.x) * a.value) / (a.value - b.value);
      area(a.x, a.value, x, 0);
      area(x, 0, b.x, b.value);
    } else {
      area(a.x, a.value, b.x, b.value);
    }
  }
}

/** Smallest and largest of a list of any length. */
function minMax(values: number[]): [number, number] {
  let lo = Infinity;
  let hi = -Infinity;
  for (const v of values) {
    lo = Math.min(lo, v);
    hi = Math.max(hi, v);
  }
  return values.length ? [lo, hi] : [0, 0];
}
