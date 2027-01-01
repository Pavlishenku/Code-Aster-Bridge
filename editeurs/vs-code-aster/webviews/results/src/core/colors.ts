/** Colour scale and axis ticks of the results viewer. */

/** Classic finite-element rainbow, blue (low) to red (high), at t in [0, 1]. */
export function rainbow(t: number): [number, number, number] {
  const x = Math.min(1, Math.max(0, Number.isFinite(t) ? t : 0));
  const stops: [number, number, number][] = [
    [30, 60, 200],
    [0, 170, 230],
    [40, 190, 90],
    [240, 220, 40],
    [220, 50, 40],
  ];
  const f = x * (stops.length - 1);
  const i = Math.min(stops.length - 2, Math.floor(f));
  const a = f - i;
  const c0 = stops[i];
  const c1 = stops[i + 1];
  return [0, 1, 2].map((k) => Math.round(c0[k] + a * (c1[k] - c0[k]))) as [number, number, number];
}

export function css(rgb: [number, number, number], alpha = 1): string {
  return alpha >= 1
    ? `rgb(${rgb[0]},${rgb[1]},${rgb[2]})`
    : `rgba(${rgb[0]},${rgb[1]},${rgb[2]},${alpha})`;
}

/** About `count` round tick values covering [lo, hi] (1, 2 or 5 times a power of ten). */
export function niceTicks(lo: number, hi: number, count = 5): number[] {
  if (!Number.isFinite(lo) || !Number.isFinite(hi)) {
    return [];
  }
  if (hi === lo) {
    return [lo];
  }
  const raw = (hi - lo) / Math.max(1, count);
  const p = Math.pow(10, Math.floor(Math.log10(raw)));
  const step = [1, 2, 5, 10].map((m) => m * p).find((s) => s >= raw * 0.999) ?? 10 * p;
  const out: number[] = [];
  for (let v = Math.ceil(lo / step - 1e-9) * step; v <= hi + step * 1e-9; v += step) {
    out.push(Math.abs(v) < step * 1e-9 ? 0 : v);
  }
  return out;
}

/** Engineering display of a value: 4 significant digits, exponent outside 1e-3..1e6. */
export function formatValue(v: number): string {
  if (!Number.isFinite(v)) {
    return '-';
  }
  const a = Math.abs(v);
  if (a !== 0 && (a < 1e-3 || a >= 1e6)) {
    return v.toExponential(3);
  }
  return Number(v.toPrecision(4)).toString();
}
