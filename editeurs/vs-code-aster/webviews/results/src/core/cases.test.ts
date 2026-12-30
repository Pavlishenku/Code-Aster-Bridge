/**
 * Combinations of load cases against code_aster: chain.rmed holds the cases G and Q, and
 * 1.35 G + 1.5 Q solved directly. Extremes, units and report of what is displayed.
 */
import { describe, it, expect, beforeAll } from 'vitest';
import { loadFixture } from '../../../../tests/fixtures/results/load';
import type { Fixture } from '../../../../tests/fixtures/results/load';
import type { FieldPayload } from '../../../../src/med/resultsTypes';
import { isLinearQuantity } from '../../../../src/med/superposition';
import { caseId, combinationCase, formula, parseCombinations, stepCase } from './cases';
import type { Combination } from './cases';
import { extremes } from './extremes';
import { buildScene, faceValues } from './model';
import { valueRange } from '../render';
import { fr, placeText, reportHtml } from './report';
import type { ReportData } from './report';
import { lengthUnit, unitOf } from './units';

let fx: Fixture;
beforeAll(async () => {
  fx = await loadFixture('chain.rmed');
});

const ELU: Combination = {
  name: 'ELU',
  terms: [
    { result: 'RESG', order: 1, coef: 1.35 },
    { result: 'RESQ', order: 1, coef: 1.5 },
  ],
};

describe('linear combination', () => {
  it.each(['EFGE_ELNO', 'DEPL'])('equals the direct solution of code_aster (%s)', async (q) => {
    const [sum] = await fx.cases([combinationCase(ELU, fx.cat.fields, q)]);
    const [direct] = await fx.series('RESU', q);
    const a = sum.nodes ?? sum.cells[0].values;
    const b = direct.nodes ?? direct.cells[0].values;
    const size = Math.max(...b.map((v) => Math.abs(v ?? 0)));
    expect(a).toHaveLength(b.length);
    expect(size).toBeGreaterThan(0);
    a.forEach((v, i) => expect(Math.abs(v! - b[i]!)).toBeLessThan(1e-9 * size));
    expect(sum.stepKey).toBe('combination ELU');
  });

  it('says what is missing instead of combining something else', async () => {
    const f = fx.cat.fields;
    const one = (t: Partial<Combination['terms'][0]>): Combination => ({
      name: 'C',
      terms: [{ result: 'RESG', order: 1, coef: 1, ...t }],
    });
    expect(() => combinationCase(one({ result: 'RESX' }), f, 'DEPL')).toThrow(/RESX has no field/);
    expect(() => combinationCase(one({ order: 2 }), f, 'DEPL')).toThrow(/no order 2/);
    expect(() => combinationCase(one({ coef: NaN }), f, 'DEPL')).toThrow(/not a number/);
    expect(() => combinationCase({ name: 'C', terms: [] }, f, 'DEPL')).toThrow(/no term/);
    // invariants, internal variables: not linear in the loads
    expect(() => combinationCase(one({}), f, 'SIEQ_ELGA')).toThrow(/not linear/);
    expect(['EFGE_ELNO', 'SIEF_ELGA', 'REAC_NODA'].every(isLinearQuantity)).toBe(true);
    expect(['SIEQ_ELNO', 'VARI_ELGA', 'EPSG_ELGA', 'ENEL_ELGA'].some(isLinearQuantity)).toBe(false);
  });

  it('refuses cases on different supports: a missing value is not zero', async () => {
    // fixture.rmed: RESB lives on the frame, RESP on the plate, two models of one mesh
    const other = await loadFixture('fixture.rmed');
    const mixed: Combination = {
      name: 'C',
      terms: [
        { result: 'RESB', order: 1, coef: 1 },
        { result: 'RESP', order: 1, coef: 1 },
      ],
    };
    const ask = (q: string) => other.cases([combinationCase(mixed, other.cat.fields, q)]);
    await expect(ask('DEPL')).rejects.toThrow(/not defined on the same nodes/);
    await expect(ask('EFGE_ELNO')).rejects.toThrow(/same components/);
  });

  it('reads the stored combinations back, and tells two definitions apart', () => {
    const stored: unknown = JSON.parse(
      JSON.stringify([ELU, { name: 'x', terms: [{ result: 'RESG', order: 1, coef: NaN }] }])
    );
    const back = parseCombinations(stored);
    expect(back[0]).toEqual(ELU);
    expect(back[1].terms[0].coef).toBeNaN();
    expect(parseCombinations('?')).toEqual([]);
    expect(formula({ name: '', terms: [ELU.terms[0], { ...ELU.terms[1], coef: -1.5 }] })).toBe(
      '1.35 x RESG(1) - 1.5 x RESQ(1)'
    );
    const changed = { ...ELU, terms: [ELU.terms[0], { ...ELU.terms[1], coef: 0 }] };
    const id = (c: Combination) => caseId(combinationCase(c, fx.cat.fields, 'DEPL'));
    expect(id(changed)).not.toBe(id(ELU));
  });
});

describe('extremes and report', () => {
  const units = unitOf('kN', 'EFGE_ELNO', 'MFY');

  it('finds the extremes, their place and the case that gives them', async () => {
    const scene = buildScene(fx.cat.mesh);
    const q = await fx.series('RESQ', 'EFGE_ELNO'); // Q and -0.5 Q
    const mt = extremes(scene, fx.cat.mesh, q, q[0].components.indexOf('MT'))!;
    // torsion of the mast by the tip load FY on an arm of 7 m
    expect(mt.max.value).toBeCloseTo(2e3 * 7, 5);
    expect(mt.max.index).toBe(0);
    expect(mt.min.value).toBeCloseTo(-0.5 * 2e3 * 7, 5);
    expect(mt.min.index).toBe(1);
    const d = await fx.series('RESG', 'DEPL');
    const dz = extremes(scene, fx.cat.mesh, d, d[0].components.indexOf('DZ'))!;
    expect(dz.min.place).toEqual({ kind: 'node', node: expect.toSatisfy((n) => n % 7 === 6) });
  });

  it('takes every Gauss point of a plate into the extremes, the colours their mean', () => {
    const conn = [0, 1, 2, 3];
    const mesh = {
      name: 'q',
      coords: [0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0],
      cellGroups: [],
      blocks: [
        {
          type: 'QU4',
          dim: 2,
          nodesPerCell: 4,
          corners: 4,
          count: 1,
          conn,
          numbers: [1],
          groups: [[]],
        },
      ],
    };
    const f: FieldPayload = {
      field: 'RESU____SIEF_ELGA',
      stepKey: '1',
      components: ['SIXX'],
      support: 'ELGA',
      cells: [{ type: 'QU4', perCell: 4, values: [1, 2, 3, 10] }],
    };
    const scene = buildScene(mesh);
    const e = extremes(scene, mesh, [f], 0)!;
    expect([e.min.value, e.max.value]).toEqual([1, 10]);
    const trace = { ...f, cells: [{ ...f.cells[0], values: [-1e-14, 2, 3, 10] }] };
    expect(extremes(scene, mesh, [trace], 0)!.min.value).toBe(0);
    expect(faceValues(f, scene.faces[0], 0)).toEqual([4, 4, 4, 4]);
    // colour range: a value uniform up to rounding is one value
    const near = { ...f, support: 'ELNO' as const };
    const range = (values: number[]) =>
      valueRange({ scene, mesh, comp: 0 }, { ...near, cells: [{ ...f.cells[0], values }] });
    expect(range([1, 2, 3, 10])).toEqual([1, 10]);
    const [lo, hi] = range([3.4e6, 3.4e6 + 1e-7, 3.4e6, 3.4e6 - 1e-7]);
    expect(lo).toBe(hi);
  });

  it('knows the units of the components in the chosen system', () => {
    expect(units).toEqual({ label: 'kN.m', factor: 1e-3 });
    expect(unitOf('kN', 'DEPL', 'DZ')).toEqual({ label: 'mm', factor: 1e3 });
    expect(unitOf('N-m', 'REAC_NODA', 'DRY').label).toBe('N.m');
    expect(unitOf('MN-m', 'SIEF_ELGA', 'SIXX').label).toBe('MPa');
    expect(unitOf('kN', 'SIPO_ELNO', 'MFY').label).toBe('MPa');
    expect(unitOf('none', 'DEPL', 'DZ')).toEqual({ label: '', factor: 1 });
    // not a known quantity: shown as stored
    expect(unitOf('kN', 'VARI_ELGA', 'V1')).toEqual({ label: '', factor: 1 });
    expect(lengthUnit('kN')).toBe('m');
  });

  it('writes one self-contained page, the text escaped', async () => {
    const scene = buildScene(fx.cat.mesh);
    const [f] = await fx.cases([combinationCase(ELU, fx.cat.fields, 'EFGE_ELNO')]);
    const e = extremes(scene, fx.cat.mesh, [f], f.components.indexOf('MFY'))!;
    // clamp: 1.35 x (1e4 x 7 + 3e3 x 5)
    expect(e.max.value).toBeCloseTo(1.35 * 85000, 4);
    expect(placeText(e.max.place, scene.cellGroups, 'm')).toMatch(
      /^maille \d+ \((MIXTE|DROIT)\), x = 0 m$/
    );
    const data: ReportData = {
      file: 'C:\\études\\pont <1>.rmed',
      mesh: 'M',
      date: new Date(2026, 0, 2, 3, 4, 5),
      result: 'RESG',
      quantity: 'EFGE_ELNO',
      support: 'ELNO',
      component: 'MFY (kN.m)',
      cases: ['ELU'],
      envelope: false,
      units: 'N, m',
      view: 'data:image/png;base64,AAAA',
      profile: { svg: '<svg></svg>', caption: 'c' },
      rows: [{ component: 'MFY', unit: units, ...e }],
      lengthUnit: 'm',
      cellGroups: scene.cellGroups,
      combinations: [ELU],
    };
    const html = reportHtml(data);
    expect(html).toContain('pont &lt;1&gt;.rmed');
    expect(html).toContain(`<td class="n">${fr(114.75)}</td>`);
    expect(fr(114.75)).toBe('114,8');
    expect(html).toContain('1,35 × RESG (1) + 1,5 × RESQ (1)');
    expect(html).toContain('non linéaires');
    // nothing is fetched: the only address is the picture itself
    expect([...html.matchAll(/(?:src|href)="([^"]{0,5})/g)].map((m) => m[1])).toEqual(['data:']);
    expect(html).not.toMatch(/https?:|<script/);
    expect(reportHtml({ ...data, combinations: [] })).not.toContain('Superposition');
  });

  it('asks for a plain step without a combination', () => {
    const f = fx.field('RESQ', 'DEPL');
    expect(stepCase(f, f.steps[1]).terms).toEqual([
      { field: f.name, step: f.steps[1].key, coef: 1 },
    ]);
  });
});
