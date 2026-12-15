/**
 * Scene, field accessors, envelope, camera and scale of the results viewer, on the
 * payloads the extension host sends for tests/fixtures/results (values printed by
 * code_aster in fixture.resu).
 */
import { describe, it, expect, beforeAll } from 'vitest';
import * as path from 'path';
import { readFieldSeries, readMedResults } from '../../../../src/med/medResults';
import { catalogPayload, fieldPayload } from '../../../../src/med/resultsPayload';
import type { CatalogPayload, FieldPayload } from '../../../../src/med/resultsTypes';
import { buildScene, beamValues, envelope, faceValues, localYOf, nodeMotion } from './model';
import { basis, fitCamera, preferredView, projector, standardView } from './view';
import { formatValue, niceTicks, rainbow } from './colors';
import { dot } from './vec';
import type { Vec3 } from './vec';

const FIX = path.resolve(__dirname, '../../../../tests/fixtures/results');

async function load(
  name: string
): Promise<{ cat: CatalogPayload; series: (f: string) => FieldPayload[] }> {
  const file = path.join(FIX, name);
  const raw = await readMedResults(file);
  // what crosses the webview boundary is JSON: check the payload survives it
  const cat = JSON.parse(JSON.stringify(catalogPayload(file, raw))) as CatalogPayload;
  const data = new Map<string, FieldPayload[]>();
  for (const f of raw.fields) {
    const v = await readFieldSeries(
      file,
      raw.mesh,
      f.name,
      f.steps.map((s) => s.key)
    );
    data.set(f.name, JSON.parse(JSON.stringify(v.map(fieldPayload))) as FieldPayload[]);
  }
  return { cat, series: (f) => data.get(f)! };
}

let fx: Awaited<ReturnType<typeof load>>;
beforeAll(async () => {
  fx = await load('fixture.rmed');
});

describe('scene of the portal frame and plate', () => {
  it('holds the beams, the faces, their groups and the extent', () => {
    const s = buildScene(fx.cat.mesh);
    expect(s.beams.map((b) => b.number)).toEqual([1, 2, 3, 4]);
    expect(s.faces.map((f) => f.number)).toEqual([5, 6, 7, 8]);
    expect(s.faces[0].nodes).toEqual([5, 6, 9, 8]); // P1 P2 P5 P4, 0-based
    expect(s.beams[2].groups.map((g) => s.cellGroups[g])).toContain('POUTRE');
    expect(s.size).toBe(6);
  });

  it('reads beam values at the element ends and plate values at the corners', () => {
    const s = buildScene(fx.cat.mesh);
    const efge = fx.series('RESB____EFGE_ELNO')[1];
    const v = beamValues(efge, fx.cat.mesh, s.beams[2], efge.components.indexOf('MFY'));
    expect(v.map((p) => p.s)).toEqual([0, 1]);
    expect(v[0].value).toBeCloseTo(-9.38288428593677e4, 8);
    expect(v[1].value).toBeCloseTo(7.21522166256874e4, 8);
    const plate = fx.series('RESP____EFGE_ELNO')[0];
    const mxx = faceValues(plate, s.faces[0], plate.components.indexOf('MXX'));
    // fixture.resu: cell 5, nodes 6 7 10 9
    expect(mxx[0]).toBeCloseTo(-5.55285310024096e3, 8);
    expect(mxx[1]).toBeCloseTo(-6.44714689975899e3, 8);
    expect(mxx[2]).toBeCloseTo(-1.16314303299216e3, 8);
    expect(mxx[3]).toBeCloseTo(1.38600894768112e3, 8);
  });

  it('gives the motion of a node with its rotations, none outside the field', () => {
    const depl = fx.series('RESB____DEPL')[1];
    const m = nodeMotion(depl, 2)!;
    expect(m.u[2]).toBeCloseTo(-9.37014654064787e-4, 15);
    expect(m.r![1]).toBeCloseTo(-3.70116898490687e-5, 15);
    expect(nodeMotion(depl, 6)).toBeNull(); // a plate node, outside the beam result
  });

  it('takes the elementwise min and max over the steps, skipping undefined values', () => {
    const a = fx.series('RESB____DEPL')[1];
    const half: FieldPayload = { ...a, nodes: a.nodes!.map((v) => (v === null ? null : -v / 2)) };
    const { min, max } = envelope([a, half]);
    const k = a.components.indexOf('DZ');
    const dz = a.nodes![2 * 6 + k]!;
    expect(min.nodes![2 * 6 + k]).toBe(Math.min(dz, -dz / 2));
    expect(max.nodes![2 * 6 + k]).toBe(Math.max(dz, -dz / 2));
    expect(max.nodes![6 * 6 + k]).toBeNull();
  });
});

describe('cell numbers', () => {
  it('are those of code_aster, not the MED storage order (numbers.rmed)', async () => {
    // numbers.comm reads Q1 then S1, S2: code_aster numbers them 1, 2, 3 (its Python API
    // gives the 0-based [1, 2] for the group BARRES), while MED stores SE2 before QU4
    const n = await load('numbers.rmed');
    const s = buildScene(n.cat.mesh);
    expect(s.beams.map((b) => b.number)).toEqual([2, 3]);
    expect(s.faces.map((f) => f.number)).toEqual([1]);
  });
});

describe('local axes read from the study', () => {
  it('replace the default axes of the turned cantilever', async () => {
    const o = await load('orient.rmed');
    const y = localYOf(o.series('RepLocal_Y')[0], o.cat.mesh);
    const s = buildScene(o.cat.mesh, y);
    expect(s.beams.every((b) => b.givenAxes)).toBe(true);
    expect(s.beams[0].axes.y[2]).toBeCloseTo(1, 12);
    expect(buildScene(o.cat.mesh).beams[0].axes.y[1]).toBeCloseTo(1, 12);
  });
});

describe('camera', () => {
  it('shows the standard planes with Z up', () => {
    const check = (v: 'X' | 'Y' | 'Z', right: Vec3, up: Vec3) => {
      const b = basis(standardView(v));
      right.forEach((c, k) => expect(b.right[k]).toBeCloseTo(c, 12));
      up.forEach((c, k) => expect(b.up[k]).toBeCloseTo(c, 12));
    };
    check('Y', [1, 0, 0], [0, 0, 1]);
    check('X', [0, 1, 0], [0, 0, 1]);
    check('Z', [1, 0, 0], [0, 1, 0]);
    const b = basis(standardView('ISO'));
    expect(dot(b.right, b.up)).toBeCloseTo(0, 12);
    expect(dot(b.up, b.depth)).toBeCloseTo(0, 12);
    expect(dot(b.right, b.depth)).toBeCloseTo(0, 12);
  });

  it('chooses the plane of a plane structure', () => {
    expect(preferredView([0, 0, 0, 1, 0, 0, 2, 0, 1])).toBe('Y');
    expect(preferredView([0, 0, 0, 1, 2, 0])).toBe('Z');
    expect(preferredView([0, 0, 0, 1, 2, 3])).toBe('ISO');
  });

  it('fits the structure in the canvas', () => {
    const s = buildScene(fx.cat.mesh);
    const pts = s.usedNodes.map((n) => s.coords[n]);
    const cam = fitCamera(pts, standardView('ISO'), 800, 600, 0.8);
    const P = projector(cam, 800, 600);
    const xs = pts.map((p) => P.project(p)[0]);
    const ys = pts.map((p) => P.project(p)[1]);
    expect(Math.min(...xs)).toBeGreaterThanOrEqual(0);
    expect(Math.max(...xs)).toBeLessThanOrEqual(800);
    expect(Math.min(...ys)).toBeGreaterThanOrEqual(0);
    expect(Math.max(...ys)).toBeLessThanOrEqual(600);
    // the limiting direction fills 80 % of the canvas
    const fill = Math.max(
      (Math.max(...xs) - Math.min(...xs)) / 800,
      (Math.max(...ys) - Math.min(...ys)) / 600
    );
    expect(fill).toBeCloseTo(0.8, 9);
  });
});

describe('scale', () => {
  it('puts round ticks over the range', () => {
    expect(niceTicks(0, 1, 5)).toEqual([0, 0.2, 0.4, 0.6000000000000001, 0.8, 1]);
    // span 165981 / 6 = 27664: the step is the next of 1, 2, 5 x 10^k, 50000
    expect(niceTicks(-93828.8, 72152.2, 6)).toEqual([-50000, 0, 50000]);
  });

  it('runs from blue to red', () => {
    expect(rainbow(0)).toEqual([30, 60, 200]);
    expect(rainbow(1)).toEqual([220, 50, 40]);
    expect(rainbow(NaN)).toEqual(rainbow(0));
  });

  it('prints four significant digits', () => {
    expect(formatValue(-93828.8428593677)).toBe('-93830');
    expect(formatValue(4.0e-4)).toBe('4.000e-4');
    expect(formatValue(0.96)).toBe('0.96');
  });
});
