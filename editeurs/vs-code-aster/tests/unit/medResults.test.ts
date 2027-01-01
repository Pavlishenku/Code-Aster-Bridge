/**
 * The MED results reader against code_aster's own printout of the same results.
 *
 * tests/fixtures/results/fixture.comm writes fixture.rmed (IMPR_RESU FORMAT='MED') and
 * fixture.resu (FORMAT='RESULTAT', the reference values below): a portal frame of
 * POU_D_E beams (static result at two instants, modes) and a separate DKT plate, two
 * models on one mesh, so the nodal fields carry MED profiles.
 */
import { describe, it, expect, beforeAll } from 'vitest';
import * as path from 'path';
import { readFieldValues, readMedResults } from '../../src/med/medResults';
import type { ResultsCatalog } from '../../src/med/medResults';

const FILE = path.resolve(__dirname, '../fixtures/results/fixture.rmed');
let cat: ResultsCatalog;

beforeAll(async () => {
  cat = await readMedResults(FILE);
});

function field(name: string) {
  const f = cat.fields.find((x) => x.name === name);
  expect(f, name).toBeDefined();
  return f!;
}

describe('MED results catalogue', () => {
  it('lists the fields of the three results with their support', () => {
    const names = cat.fields.map((f) => `${f.result}/${f.quantity}/${f.support}`).sort();
    expect(names).toEqual([
      'MODB/DEPL/NODE',
      'RESB/DEPL/NODE',
      'RESB/EFGE_ELNO/ELNO',
      'RESB/REAC_NODA/NODE',
      'RESB/SIEF_ELGA/ELGA',
      'RESP/DEPL/NODE',
      'RESP/EFGE_ELNO/ELNO',
    ]);
    expect(field('RESB____EFGE_ELNO').components).toEqual(['N', 'VY', 'VZ', 'MT', 'MFY', 'MFZ']);
    expect(field('RESP____EFGE_ELNO').components.slice(0, 4)).toEqual(['NXX', 'NYY', 'NXY', 'MXX']);
  });

  it('reads the instants of a static result and the frequencies of the modes', () => {
    expect(field('RESB____DEPL').steps.map((s) => [s.order, s.time])).toEqual([
      [1, 1],
      [2, 2],
    ]);
    const modes = field('MODB____DEPL').steps;
    expect(modes.map((s) => s.order)).toEqual([1, 2]);
    // fixture.resu: NUMERO D'ORDRE: 2 FREQ: 1.02323084124541E+01
    expect(modes[1].time).toBeCloseTo(10.2323084124541, 12);
  });
});

describe('MED results values', () => {
  it('places profiled nodal values on the mesh nodes (portal frame, INST 2)', async () => {
    const f = field('RESB____DEPL');
    const v = await readFieldValues(FILE, cat.mesh, f.name, f.steps[1].key);
    const at = (node: number, comp: string) => v.nodes![node * 6 + f.components.indexOf(comp)];
    // fixture.resu, DEPL at INST 2: node 3 DZ, node 2 DRY, node 4 DX
    expect(at(2, 'DZ')).toBeCloseTo(-9.37014654064787e-4, 15);
    expect(at(1, 'DRY')).toBeCloseTo(3.40135737365084e-4, 15);
    expect(at(3, 'DX')).toBeCloseTo(3.96768126342072e-4, 15);
    // plate nodes are outside the profile of the beam result
    expect(Number.isNaN(at(6, 'DZ'))).toBe(true);
  });

  it('reads element-node values cell by cell, in connectivity order', async () => {
    const f = field('RESB____EFGE_ELNO');
    const v = await readFieldValues(FILE, cat.mesh, f.name, f.steps[1].key);
    const se2 = v.cells.find((c) => c.type === 'SE2')!;
    expect(se2.perCell).toBe(2);
    const at = (cell: number, node: number, comp: string) =>
      se2.values[(cell * 2 + node) * 6 + f.components.indexOf(comp)];
    // fixture.resu: element 2, MFY at its nodes 2 and 3; element 4, N
    expect(at(1, 0, 'MFY')).toBeCloseTo(4.01900976555771e4, 9);
    expect(at(1, 1, 'MFY')).toBeCloseTo(-9.38288428593677e4, 9);
    expect(at(3, 0, 'N')).toBeCloseTo(-5.53270198283517e4, 9);
    expect(at(0, 1, 'VZ')).toBeCloseTo(1.1024762498053e4, 9);
  });

  it('reads plate generalised forces (DKT, QUAD4)', async () => {
    const f = field('RESP____EFGE_ELNO');
    const v = await readFieldValues(FILE, cat.mesh, f.name, f.steps[0].key);
    const qu4 = v.cells.find((c) => c.type === 'QU4')!;
    const n = f.components.length;
    const mxx = (cell: number, node: number) =>
      qu4.values[(cell * 4 + node) * n + f.components.indexOf('MXX')];
    // fixture.resu: element 5 (first quadrangle), nodes 6 7 10 9; element 8, node 14
    expect(mxx(0, 0)).toBeCloseTo(-5.55285310024096e3, 8);
    expect(mxx(0, 2)).toBeCloseTo(-1.16314303299216e3, 8);
    expect(mxx(3, 2)).toBeCloseTo(-6.08314705841844e2, 8);
  });

  it('reads Gauss-point values with their positions on the segment', async () => {
    const f = field('RESB____SIEF_ELGA');
    const v = await readFieldValues(FILE, cat.mesh, f.name, f.steps[1].key);
    const se2 = v.cells.find((c) => c.type === 'SE2')!;
    expect(se2.perCell).toBe(3);
    // three-point Gauss rule on [-1, 1]: -sqrt(3/5), 0, sqrt(3/5)
    expect(se2.gauss!.map((g) => Math.abs(g))).toEqual(
      expect.arrayContaining([0, expect.closeTo(Math.sqrt(0.6), 12)])
    );
    // the axial force is constant along a beam: element 4, N = -55327.0198...
    const n = f.components.indexOf('N');
    for (let p = 0; p < 3; p++) {
      expect(se2.values[(3 * 3 + p) * f.components.length + n]).toBeCloseTo(-5.53270198283517e4, 8);
    }
  });
});
