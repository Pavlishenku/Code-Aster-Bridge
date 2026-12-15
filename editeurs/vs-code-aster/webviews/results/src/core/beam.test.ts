/**
 * Beam axes, deformed shape and diagram sides against code_aster and closed forms.
 *
 * axes.rmed: the local axes code_aster gives nine beams without ORIENTATION
 * (IMPR_CONCEPT, REPERE_LOCAL = 'ELNO'); orient.rmed: a cantilever with ANGL_VRIL = 90
 * and tip loads, whose deflection and bending moments have closed forms.
 */
import { describe, it, expect } from 'vitest';
import * as path from 'path';
import { readFieldValues, readMedResults } from '../../../../src/med/medResults';
import type { ResultsCatalog } from '../../../../src/med/medResults';
import { axesFromY, beamDisplacement, defaultAxes, diagramDirection, pointAbscissae } from './beam';
import { dot, scale } from './vec';
import type { Vec3 } from './vec';

const FIX = path.resolve(__dirname, '../../../../tests/fixtures/results');

function node(cat: ResultsCatalog, n: number): Vec3 {
  const c = cat.mesh.coords;
  return [c[3 * n], c[3 * n + 1], c[3 * n + 2]];
}

async function cellVectors(file: string, cat: ResultsCatalog, name: string): Promise<Vec3[]> {
  const f = cat.fields.find((x) => x.name === name)!;
  const v = await readFieldValues(file, cat.mesh, name, f.steps[0].key);
  const se2 = v.cells.find((c) => c.type === 'SE2')!;
  const out: Vec3[] = [];
  for (let e = 0; e < se2.values.length / 6; e++) {
    // first node of the element: X, Y, Z
    out.push([se2.values[e * 6], se2.values[e * 6 + 1], se2.values[e * 6 + 2]]);
  }
  return out;
}

describe('beam local axes', () => {
  it('match code_aster for beams with no ORIENTATION, vertical ones included', async () => {
    const file = path.join(FIX, 'axes.rmed');
    const cat = await readMedResults(file);
    const block = cat.mesh.blocks.find((b) => b.type === 'SE2')!;
    const ys = await cellVectors(file, cat, 'RepLocal_Y');
    const zs = await cellVectors(file, cat, 'RepLocal_Z');
    expect(block.count).toBe(9);
    for (let e = 0; e < block.count; e++) {
      const a = defaultAxes(node(cat, block.conn[2 * e]), node(cat, block.conn[2 * e + 1]));
      for (let k = 0; k < 3; k++) {
        expect(a.y[k], `element ${e + 1} y`).toBeCloseTo(ys[e][k], 12);
        expect(a.z[k], `element ${e + 1} z`).toBeCloseTo(zs[e][k], 12);
      }
    }
  });

  it('take the y axis written by code_aster when the section is turned', async () => {
    const file = path.join(FIX, 'orient.rmed');
    const cat = await readMedResults(file);
    const ys = await cellVectors(file, cat, 'RepLocal_Y');
    const a = axesFromY(node(cat, 0), node(cat, 1), ys[0]);
    // ANGL_VRIL = 90 degrees about x = global X: y becomes Z, z becomes -Y
    expect(a.y.map((v) => v + 0)).toEqual([0, expect.closeTo(0, 15), 1]);
    expect(a.z[1]).toBeCloseTo(-1, 15);
  });
});

describe('deformed shape and diagrams of a cantilever (orient.rmed)', () => {
  // L = 4 m, E = 2e11 Pa, section HY = 0.2, HZ = 0.4 turned by 90 degrees:
  // tip load FZ = -1e4 N bends about local z (Iz = 0.4 * 0.2^3 / 12),
  // tip load FY = 2e3 N about local y (Iy = 0.2 * 0.4^3 / 12)
  const L = 4;
  const E = 2e11;
  const Iz = (0.4 * 0.2 ** 3) / 12;
  const Iy = (0.2 * 0.4 ** 3) / 12;
  const w = (P: number, EI: number, x: number) => (P * x * x * (3 * L - x)) / (6 * EI);

  it('interpolates the exact cubic between the nodes (Hermite)', async () => {
    const file = path.join(FIX, 'orient.rmed');
    const cat = await readMedResults(file);
    const f = cat.fields.find((x) => x.quantity === 'DEPL')!;
    const v = await readFieldValues(file, cat.mesh, f.name, f.steps[0].key);
    const d = v.nodes!;
    const u = (n: number): Vec3 => [d[6 * n], d[6 * n + 1], d[6 * n + 2]];
    const r = (n: number): Vec3 => [d[6 * n + 3], d[6 * n + 4], d[6 * n + 5]];
    const block = cat.mesh.blocks.find((b) => b.type === 'SE2')!;
    for (let e = 0; e < 4; e++) {
      const n1 = block.conn[2 * e];
      const n2 = block.conn[2 * e + 1];
      const axes = defaultAxes(node(cat, n1), node(cat, n2));
      for (const s of [0.25, 0.5, 0.8]) {
        const x = node(cat, n1)[0] + s * axes.length;
        const du = beamDisplacement(axes, u(n1), u(n2), r(n1), r(n2), s);
        expect(du[2]).toBeCloseTo(w(-1e4, E * Iz, x), 14);
        expect(du[1]).toBeCloseTo(w(2e3, E * Iy, x), 14);
      }
      // without rotations the chord is drawn: the midpoint of the end values
      const lin = beamDisplacement(axes, u(n1), u(n2), null, null, 0.5);
      expect(lin[2]).toBeCloseTo((u(n1)[2] + u(n2)[2]) / 2, 15);
    }
  });

  it('draws the bending moments on the tension side', async () => {
    const file = path.join(FIX, 'orient.rmed');
    const cat = await readMedResults(file);
    const f = cat.fields.find((x) => x.quantity === 'EFGE_ELNO')!;
    const v = await readFieldValues(file, cat.mesh, f.name, f.steps[0].key);
    const val = v.cells[0].values;
    const comp = (k: string) => val[f.components.indexOf(k)]; // element 1, clamped end
    const ys = await cellVectors(file, cat, 'RepLocal_Y');
    const axes = axesFromY(node(cat, 0), node(cat, 1), ys[0]);
    const depth: Vec3 = [0, 1, 0];
    // closed form at the clamp: |M| = P L
    expect(Math.abs(comp('MFZ'))).toBeCloseTo(1e4 * L, 6);
    expect(Math.abs(comp('MFY'))).toBeCloseTo(2e3 * L, 6);
    // the tip load FZ < 0 stretches the top fibre at the clamp: drawn towards +Z
    const up = scale(diagramDirection('MFZ', axes, depth), comp('MFZ'));
    expect(dot(up, [0, 0, 1])).toBeCloseTo(4e4, 6);
    // the tip load FY > 0 stretches the fibre on the -Y side: drawn towards -Y
    const side = scale(diagramDirection('MFY', axes, depth), comp('MFY'));
    expect(dot(side, [0, 1, 0])).toBeCloseTo(-8e3, 6);
  });

  it('draws the sagging moment of the portal beam below it (fixture.rmed)', async () => {
    const file = path.join(FIX, 'fixture.rmed');
    const cat = await readMedResults(file);
    const f = cat.fields.find((x) => x.name === 'RESB____EFGE_ELNO')!;
    const v = await readFieldValues(file, cat.mesh, f.name, f.steps[1].key);
    const se2 = v.cells.find((c) => c.type === 'SE2')!;
    // element 3 runs from N3 (load point, x = 3) to N4 along X
    const mfy = se2.values[(2 * 2 + 0) * 6 + f.components.indexOf('MFY')];
    const axes = defaultAxes([3, 0, 4], [6, 0, 4]);
    const off = scale(diagramDirection('MFY', axes, [0, 1, 0]), mfy);
    // the downward load at N3 stretches the bottom fibre: the diagram hangs below
    expect(off[2]).toBeLessThan(0);
    expect(off[2]).toBeCloseTo(-93828.8428593677, 6);
  });
});

describe('beam values at points (fixture.rmed)', () => {
  it('places the three SIEF_ELGA values of a beam at its ends and middle', async () => {
    const file = path.join(FIX, 'fixture.rmed');
    const cat = await readMedResults(file);
    const elno = cat.fields.find((x) => x.name === 'RESB____EFGE_ELNO')!;
    const elga = cat.fields.find((x) => x.name === 'RESB____SIEF_ELGA')!;
    const a = (await readFieldValues(file, cat.mesh, elno.name, elno.steps[1].key)).cells[0];
    const g = (await readFieldValues(file, cat.mesh, elga.name, elga.steps[1].key)).cells[0];
    const k = elno.components.indexOf('MFY');
    expect(pointAbscissae(3, 'ELGA')).toEqual([0, 0.5, 1]);
    for (let e = 0; e < 4; e++) {
      const end1 = a.values[e * 2 * 6 + k];
      const end2 = a.values[(e * 2 + 1) * 6 + k];
      // code_aster writes the end values, and their mean in the middle (te0144)
      expect(g.values[e * 3 * 6 + k]).toBeCloseTo(end1, 6);
      expect(g.values[(e * 3 + 1) * 6 + k]).toBeCloseTo((end1 + end2) / 2, 6);
      expect(g.values[(e * 3 + 2) * 6 + k]).toBeCloseTo(end2, 6);
    }
  });
});
