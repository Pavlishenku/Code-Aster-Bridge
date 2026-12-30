/**
 * The structure and field values as the results viewer draws them: beams (segments)
 * with their local axes, faces (plates, shells) by their corner nodes, and accessors
 * to the values of a field at a node, along a beam or at the corners of a face.
 */
import type {
  CellValuesPayload,
  FieldPayload,
  MeshPayload,
} from '../../../../src/med/resultsTypes';
import { axesFromY, defaultAxes, pointAbscissae } from './beam';
import type { Axes } from './beam';
import type { Vec3 } from './vec';

export interface Beam {
  /** index of the block in the mesh and of the cell in the block */
  block: number;
  cell: number;
  /** number of the cell (code_aster's, from the file) */
  number: number;
  type: string;
  n1: number;
  n2: number;
  axes: Axes;
  /** the axes come from the study (IMPR_CONCEPT), not from the default rule */
  givenAxes: boolean;
  groups: number[];
}

export interface Face {
  block: number;
  cell: number;
  number: number;
  type: string;
  /** corner nodes, in connectivity order */
  nodes: number[];
  groups: number[];
}

export interface Scene {
  coords: Vec3[];
  beams: Beam[];
  faces: Face[];
  /** nodes used by a beam or a face */
  usedNodes: number[];
  /** largest extent of the structure */
  size: number;
  cellGroups: string[];
}

/** Local y axis of each beam (by cell number) from a RepLocal_Y field. */
export function localYOf(field: FieldPayload | undefined, mesh: MeshPayload): Map<number, Vec3> {
  const out = new Map<number, Vec3>();
  if (!field) {
    return out;
  }
  for (const cv of field.cells) {
    const block = mesh.blocks.find((b) => b.type === cv.type);
    if (!block || block.dim !== 1) {
      continue;
    }
    const n = field.components.length;
    for (let c = 0; c < block.count; c++) {
      const v = cv.values.slice(c * cv.perCell * n, c * cv.perCell * n + 3);
      if (v.length === 3 && v.every((x) => x !== null)) {
        out.set(block.numbers[c], v as Vec3);
      }
    }
  }
  return out;
}

export function buildScene(mesh: MeshPayload, localY = new Map<number, Vec3>()): Scene {
  const coords: Vec3[] = [];
  for (let i = 0; i < mesh.coords.length; i += 3) {
    coords.push([mesh.coords[i], mesh.coords[i + 1], mesh.coords[i + 2]]);
  }
  const beams: Beam[] = [];
  const faces: Face[] = [];
  const used = new Set<number>();
  mesh.blocks.forEach((b, bi) => {
    for (let c = 0; c < b.count; c++) {
      const conn = b.conn.slice(c * b.nodesPerCell, (c + 1) * b.nodesPerCell);
      const number = b.numbers[c];
      if (b.dim === 1) {
        const [n1, n2] = conn;
        const y = localY.get(number);
        beams.push({
          block: bi,
          cell: c,
          number,
          type: b.type,
          n1,
          n2,
          axes: y ? axesFromY(coords[n1], coords[n2], y) : defaultAxes(coords[n1], coords[n2]),
          givenAxes: Boolean(y),
          groups: b.groups[c] ?? [],
        });
        used.add(n1);
        used.add(n2);
      } else if (b.dim === 2) {
        const nodes = conn.slice(0, b.corners);
        faces.push({ block: bi, cell: c, number, type: b.type, nodes, groups: b.groups[c] ?? [] });
        nodes.forEach((n) => used.add(n));
      }
    }
  });
  const usedNodes = [...used].sort((a, b) => a - b);
  let size = 0;
  for (let k = 0; k < 3; k++) {
    const v = usedNodes.map((n) => coords[n][k]);
    if (v.length) {
      size = Math.max(size, Math.max(...v) - Math.min(...v));
    }
  }
  return { coords, beams, faces, usedNodes, size: size || 1, cellGroups: mesh.cellGroups };
}

/** Value of a component at a node, NaN when undefined. */
export function nodeValue(field: FieldPayload, node: number, comp: number): number {
  const v = field.nodes?.[node * field.components.length + comp];
  return v ?? NaN;
}

/** Translation (and rotation when present) of a node from a displacement field. */
export function nodeMotion(field: FieldPayload, node: number): { u: Vec3; r: Vec3 | null } | null {
  const k = (name: string) => field.components.indexOf(name);
  const get = (name: string) => {
    const i = k(name);
    return i < 0 ? 0 : nodeValue(field, node, i);
  };
  const u: Vec3 = [get('DX'), get('DY'), get('DZ')];
  if (u.some((x) => Number.isNaN(x))) {
    return null;
  }
  const hasRot = k('DRX') >= 0 || k('DRY') >= 0 || k('DRZ') >= 0;
  const r: Vec3 = [get('DRX'), get('DRY'), get('DRZ')];
  return { u, r: hasRot && !r.some((x) => Number.isNaN(x)) ? r : null };
}

/**
 * Stored values that hold a cell: those of its type, and among several (cells whose number
 * of points differs) the one where the cell is defined.
 */
function valuesOfCell(field: FieldPayload, type: string, cell: number) {
  const own = field.cells.filter((c) => c.type === type);
  if (own.length < 2) {
    return own[0] as CellValuesPayload | undefined;
  }
  const n = field.components.length;
  return own.find((c) =>
    c.values.slice(cell * c.perCell * n, (cell + 1) * c.perCell * n).some((v) => v !== null)
  );
}

export interface ValuePoint {
  /** abscissa along the beam, 0..1 */
  s: number;
  value: number;
}

/**
 * Values of a component along a beam: ELNO at the ends, ELGA at the Gauss points, a
 * nodal field at its two nodes. Sorted by abscissa; empty where the field is undefined.
 */
export function beamValues(
  field: FieldPayload,
  mesh: MeshPayload,
  beam: Beam,
  comp: number
): ValuePoint[] {
  const n = field.components.length;
  if (field.support === 'NODE') {
    const a = nodeValue(field, beam.n1, comp);
    const b = nodeValue(field, beam.n2, comp);
    return Number.isNaN(a) || Number.isNaN(b)
      ? []
      : [
          { s: 0, value: a },
          { s: 1, value: b },
        ];
  }
  const type = mesh.blocks[beam.block].type;
  const cv = valuesOfCell(field, type, beam.cell);
  if (!cv) {
    return [];
  }
  // stresses of the fibres: at the Gauss points
  const atGauss = field.support === 'ELGA' && cv.sub;
  const abs = pointAbscissae(
    cv.perCell,
    field.support === 'ELGA' ? 'ELGA' : 'ELNO',
    atGauss ? cv.gauss : undefined
  );
  const out: ValuePoint[] = [];
  for (let p = 0; p < cv.perCell; p++) {
    const v = cv.values[(beam.cell * cv.perCell + p) * n + comp];
    if (v !== null && v !== undefined) {
      out.push({ s: abs[p], value: v });
    }
  }
  return out.sort((a, b) => a.s - b.s);
}

/** Values of a component as stored for a face: at its nodes, or at its Gauss points. */
export function faceStored(field: FieldPayload, face: Face, comp: number): number[] {
  const n = field.components.length;
  if (field.support === 'NODE') {
    return face.nodes.map((node) => nodeValue(field, node, comp));
  }
  const cv = valuesOfCell(field, face.type, face.cell);
  const count = !cv ? 0 : field.support === 'ELNO' ? face.nodes.length : cv.perCell;
  return Array.from(
    { length: count },
    (_, p) => cv!.values[(face.cell * cv!.perCell + p) * n + comp] ?? NaN
  );
}

/** Values at the corners of a face, for the colours: Gauss points give their mean. */
export function faceValues(field: FieldPayload, face: Face, comp: number): number[] {
  const stored = faceStored(field, face, comp);
  if (field.support !== 'ELGA' && stored.length) {
    return stored;
  }
  const known = stored.filter((v) => !Number.isNaN(v));
  const mean = known.length ? known.reduce((a, v) => a + v, 0) / known.length : NaN;
  return face.nodes.map(() => mean);
}

/** Elementwise minimum and maximum of a field over steps, undefined values ignored. */
export function envelope(series: FieldPayload[]): { min: FieldPayload; max: FieldPayload } {
  const first = series[0];
  const fold = (arrays: (number | null)[][], pick: (a: number, b: number) => number) =>
    arrays[0].map((_, i) => {
      let acc: number | null = null;
      for (const a of arrays) {
        const v = a[i];
        if (v !== null && v !== undefined) {
          acc = acc === null ? v : pick(acc, v);
        }
      }
      return acc;
    });
  const build = (pick: (a: number, b: number) => number): FieldPayload => ({
    ...first,
    stepKey: pick === Math.min ? 'MIN' : 'MAX',
    nodes: first.nodes
      ? fold(
          series.map((s) => s.nodes!),
          pick
        )
      : undefined,
    cells: first.cells.map((c, k) => ({
      ...c,
      values: fold(
        series.map((s) => s.cells[k].values),
        pick
      ),
    })),
  });
  return { min: build(Math.min), max: build(Math.max) };
}
