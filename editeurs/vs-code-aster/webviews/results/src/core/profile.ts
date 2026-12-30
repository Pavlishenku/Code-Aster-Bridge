/**
 * Unfolded diagram of a component along a chain of bars: values against the cumulative
 * length, bar by bar, so that the jumps at the nodes stay.
 *
 * A bar met against its mesh direction is read as if it had been meshed in the direction
 * of the chain (section not turned): code_aster's local axes are then
 *   not vertical: x -> -x, y -> -y, z ->  z    (y = Z ^ x)
 *   vertical:     x -> -x, y ->  y, z -> -z    (y = global Y)
 * and the forces are those of the other side of the cut, so that N, MT and the pair
 * attached to the axis that turns (VY, MFY; resp. VZ, MFZ) keep their sign while the
 * other pair changes it: VZ and MFZ on a bar that is not vertical, VY and MFY on a
 * vertical one. Nodal fields are in global axes and never change.
 */
import type { FieldPayload, MeshPayload } from '../../../../src/med/resultsTypes';
import { beamDisplacement } from './beam';
import type { Chain, ChainLink } from './chain';
import { beamValues, nodeMotion } from './model';
import type { Beam, ValuePoint } from './model';

export interface ProfilePoint {
  /** abscissa along the chain */
  x: number;
  /** abscissa along the bar, 0..1 from its first node */
  s: number;
  value: number;
}

/** The points of one bar, in the direction of the chain. */
export interface ProfilePiece {
  link: ChainLink;
  points: ProfilePoint[];
}

/** Components carried by local y (with the bending about z) and by local z. */
const PAIR_Y = new Set(['VY', 'MFZ', 'GAXY', 'KZ', 'SIXY', 'EPXY']);
const PAIR_Z = new Set(['VZ', 'MFY', 'GAXZ', 'KY', 'SIXZ', 'EPXZ']);
const FLIPS_LEVEL = new Set(['VZ', 'MFZ', 'GAXZ', 'KZ', 'SIXZ', 'EPXZ']);
const FLIPS_VERTICAL = new Set(['VY', 'MFY', 'GAXY', 'KY', 'SIXY', 'EPXY']);

export function isVertical(beam: Beam): boolean {
  return Math.hypot(beam.axes.x[0], beam.axes.x[1]) <= 1e-9;
}

/** +1 or -1: factor of an element component on a link of a chain. */
export function chainSign(component: string, link: ChainLink): 1 | -1 {
  if (!link.reversed) {
    return 1;
  }
  return (isVertical(link.beam) ? FLIPS_VERTICAL : FLIPS_LEVEL).has(component) ? -1 : 1;
}

/**
 * Direction of the positive values on the plot, as on the 3D diagrams (diagramDirection):
 * up is local +z for MFY and VZ, local +y for VY and MFZ, whose positive values therefore
 * go down, on the tension side.
 */
export function plotsDownwards(component: string): boolean {
  return component === 'MFZ' || component === 'KZ';
}

/** Local axis that points up on the plot, undefined for a component without direction. */
export function upwardAxis(component: string): 'y' | 'z' | undefined {
  return PAIR_Y.has(component) ? 'y' : PAIR_Z.has(component) ? 'z' : undefined;
}

const SAMPLES = 10;

/** Values along one bar: those of the field, or the cubic deformed shape for translations. */
function alongBeam(field: FieldPayload, mesh: MeshPayload, beam: Beam, comp: number): ValuePoint[] {
  const axis = ['DX', 'DY', 'DZ'].indexOf(field.components[comp]);
  if (field.support === 'NODE' && /DEPL$/.test(field.field) && axis >= 0) {
    const a = nodeMotion(field, beam.n1);
    const b = nodeMotion(field, beam.n2);
    if (a?.r && b?.r) {
      return Array.from({ length: SAMPLES + 1 }, (_, k) => {
        const s = k / SAMPLES;
        return { s, value: beamDisplacement(beam.axes, a.u, b.u, a.r, b.r, s)[axis] };
      });
    }
  }
  const values = beamValues(field, mesh, beam, comp);
  // one value per bar: constant along it
  return values.length === 1
    ? [
        { s: 0, value: values[0].value },
        { s: 1, value: values[0].value },
      ]
    : values;
}

/** Profile of a component along a chain; bars without a value are left out. */
export function profile(
  chain: Chain,
  field: FieldPayload,
  mesh: MeshPayload,
  comp: number
): ProfilePiece[] {
  if (field.field.endsWith('STRX_ELGA')) {
    // te0537: forces on the element at its two nodes, opposite signs at the two ends
    throw new Error('STRX_ELGA holds nodal forces of the elements: use EFGE_ELNO');
  }
  const out: ProfilePiece[] = [];
  for (const link of chain.links) {
    const L = link.beam.axes.length;
    const sign = field.support === 'NODE' ? 1 : chainSign(field.components[comp], link);
    const points = alongBeam(field, mesh, link.beam, comp).map((p) => ({
      x: link.start + (link.reversed ? 1 - p.s : p.s) * L,
      s: p.s,
      value: p.value === 0 ? 0 : sign * p.value,
    }));
    if (points.length) {
      out.push({ link, points: link.reversed ? points.reverse() : points });
    }
  }
  return out;
}

/** True when a bar of the chain takes this component with the opposite sign. */
export function flipsSign(chain: Chain, field: FieldPayload, comp: number): boolean {
  return (
    field.support !== 'NODE' && chain.links.some((k) => chainSign(field.components[comp], k) < 0)
  );
}

export interface EnvelopeProfile {
  min: ProfilePiece[];
  max: ProfilePiece[];
  /** index of the case that gives each extreme, by piece and point */
  minCase: number[][];
  maxCase: number[][];
}

/**
 * Minimum and maximum, point by point, of the profiles of several cases. Taken after the
 * change of sign of the bars met backwards: the largest value there is minus the smallest
 * value of the field.
 */
export function envelopeProfile(cases: ProfilePiece[][]): EnvelopeProfile {
  const pick = (better: (a: number, b: number) => boolean) => {
    const who = cases[0].map((piece) => piece.points.map(() => 0));
    const pieces = cases[0].map((piece, i) => ({
      link: piece.link,
      points: piece.points.map((p, j) => {
        let best = p.value;
        cases.forEach((c, k) => {
          const v = c[i].points[j].value;
          if (better(v, best)) {
            best = v;
            who[i][j] = k;
          }
        });
        return { ...p, value: best };
      }),
    }));
    return { pieces, who };
  };
  const lo = pick((a, b) => a < b);
  const hi = pick((a, b) => a > b);
  return { min: lo.pieces, max: hi.pieces, minCase: lo.who, maxCase: hi.who };
}

export interface Reading {
  link: ChainLink;
  s: number;
  x: number;
  value: number;
}

/**
 * Values read at an abscissa: one inside a bar, one per bar at a node (within `tol`),
 * where the two sides may differ.
 */
export function readAt(pieces: ProfilePiece[], x: number, tol = 0): Reading[] {
  const out: Reading[] = [];
  const joint = pieces
    .flatMap((p) => [p.link.start, p.link.start + p.link.beam.axes.length])
    .reduce((a, b) => (Math.abs(b - x) < Math.abs(a - x) ? b : a), Infinity);
  const at = Math.abs(joint - x) <= tol ? joint : x;
  for (const { link, points } of pieces) {
    const L = link.beam.axes.length;
    const eps = 1e-9 * Math.max(L, 1e-30);
    if (at < link.start - eps || at > link.start + L + eps) {
      continue;
    }
    const k = points.findIndex((p) => p.x >= at - eps);
    const b = points[k < 0 ? points.length - 1 : k];
    const a = points[Math.max(0, (k < 0 ? points.length : k) - 1)];
    const t = b.x > a.x ? Math.min(1, Math.max(0, (at - a.x) / (b.x - a.x))) : 1;
    const f = Math.min(1, Math.max(0, (at - link.start) / L));
    out.push({
      link,
      s: link.reversed ? 1 - f : f,
      x: at,
      value: a.value + t * (b.value - a.value),
    });
  }
  return out;
}

export interface CsvSeries {
  /** column title, e.g. "MFY (kN.m)" */
  title: string;
  pieces: ProfilePiece[];
  /** text beside each value (the case of an envelope), with its column title */
  note?: { title: string; at: (piece: number, point: number) => string };
}

/** Table of a profile, one line per bar end or point, both sides of every node. */
export function profileCsv(
  series: CsvSeries[],
  options: { separator: string; decimalComma: boolean; lengthUnit?: string; factor?: number }
): string {
  const { separator, decimalComma, lengthUnit, factor = 1 } = options;
  const num = (v: number) => {
    const t = String(Number(v.toPrecision(12)));
    return decimalComma ? t.replace('.', ',') : t;
  };
  // a name typed by the user may hold the separator
  const text = (t: string) =>
    t.includes(separator) || /["\r\n]/.test(t) ? `"${t.replace(/"/g, '""')}"` : t;
  const head = [`abscissa${lengthUnit ? ` (${lengthUnit})` : ''}`, 'cell', 'node'];
  series.forEach((s) => head.push(text(s.title), ...(s.note ? [text(s.note.title)] : [])));
  const rows = [head.join(separator)];
  series[0].pieces.forEach((piece, i) => {
    piece.points.forEach((p, j) => {
      const { beam } = piece.link;
      const node = p.s === 0 ? beam.n1 + 1 : p.s === 1 ? beam.n2 + 1 : '';
      const row = [num(p.x), String(beam.number), String(node)];
      for (const s of series) {
        row.push(num(s.pieces[i].points[j].value * factor));
        if (s.note) {
          row.push(text(s.note.at(i, j)));
        }
      }
      rows.push(row.join(separator));
    });
  });
  return rows.join('\r\n') + '\r\n';
}
