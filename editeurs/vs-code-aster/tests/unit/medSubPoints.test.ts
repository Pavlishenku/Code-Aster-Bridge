/**
 * Fields per sub-point against closed forms. sub.rmed (sub.comm): two multifibre
 * cantilevers of 6 and 4 fibres under a tip load, two DKT strips of 2 and 1 layers under a
 * tension and an end moment; two instants, factors 1 and -0.5.
 */
import { describe, it, expect, beforeAll } from 'vitest';
import * as fs from 'fs';
import * as path from 'path';
import { readCases, readFieldValues, readMedResults } from '../../src/med/medResults';
import type { FieldValues, ResultsCatalog } from '../../src/med/medResults';
import type { CaseRequest } from '../../src/med/resultsTypes';

const DIR = path.resolve(__dirname, '../fixtures/results');
const FILE = path.join(DIR, 'sub.rmed');
let cat: ResultsCatalog;
let raw: FieldValues;

const field = (quantity: string) => cat.fields.find((f) => f.quantity === quantity)!;

beforeAll(async () => {
  cat = await readMedResults(FILE);
  const f = field('SIEF_ELGA');
  raw = await readFieldValues(FILE, cat.mesh, f.name, f.steps[0].key);
});

/** Fibres of the sections, as sub.comm lists them: y, z, all of area 0.01. */
const SIX = [-0.2, 0, 0.2].flatMap((z) => [-0.1, 0.1].map((y) => [y, z]));
const FOUR = [-0.1, 0.1].flatMap((z) => [-0.15, 0.15].map((y) => [y, z]));
/** SE2/FPG2: code_aster numbers first the point next to the second node (elraga). */
const GAUSS = [1 / Math.sqrt(3), -1 / Math.sqrt(3)];

/** Stress of a fibre under FX = 1e5, FY = 2e3, FZ = -1e4 at the tip, x from the clamp. */
function fibre(section: number[][], k: number, x: number): number {
  const area = 0.01;
  const iy = section.reduce((a, [, z]) => a + area * z * z, 0);
  const iz = section.reduce((a, [y]) => a + area * y * y, 0);
  const [y, z] = section[k];
  const my = 1e4 * (2 - x);
  const mz = 2e3 * (2 - x);
  return 1e5 / (area * section.length) + (my * z) / iy - (mz * y) / iz;
}

/** Stress of a strip at z / h, N = 1e5 N/m, M = 4e3 N.m/m, h = 0.1 m. */
const layer = (zh: number) => 1e5 / 0.1 + (12 * 4e3 * zh * 0.1) / 0.1 ** 3;

const plain = (f: string, step: string): CaseRequest => ({
  key: step,
  terms: [{ field: f, step, coef: 1 }],
});

describe('layout of the sub-points', () => {
  it('lists the sections of the file with the positions of the fibres', () => {
    const layouts = field('SIEF_ELGA').subPoints!;
    expect(layouts.map((l) => [l.cellType, l.kind, l.count]).sort()).toEqual([
      ['QU4', 'layers', 3],
      ['QU4', 'layers', 6],
      ['SE2', 'fibres', 4],
      ['SE2', 'fibres', 6],
    ]);
    expect(new Set(layouts.map((l) => l.id)).size).toBe(4);
    const six = layouts.find((l) => l.cellType === 'SE2' && l.count === 6)!;
    expect(six.positions).toEqual(SIX);
    expect(field('EFGE_ELNO').subPoints).toBeUndefined();
    expect(field('DEPL').subPoints).toBeUndefined();
  });
});

describe('values of the sub-points', () => {
  it('gives each fibre its stress, cell by cell and Gauss point by Gauss point', () => {
    const c = raw.components.indexOf('SIXX');
    const n = raw.components.length;
    const beams = raw.cells.filter((x) => x.type === 'SE2');
    expect(beams.map((b) => [b.perCell, b.sub]).sort()).toEqual([
      [2, 4],
      [2, 6],
    ]);
    for (const [section, first] of [
      [SIX, 0],
      [FOUR, 2],
    ] as [number[][], number][]) {
      const b = beams.find((x) => x.sub === section.length)!;
      for (let e = 0; e < 2; e++) {
        for (let p = 0; p < 2; p++) {
          for (let k = 0; k < section.length; k++) {
            const v = b.values[(((first + e) * 2 + p) * b.sub + k) * n + c];
            const x = e + (1 + GAUSS[p]) / 2;
            expect(v, `cell ${first + e}, point ${p}, fibre ${k}`).toBeCloseTo(
              fibre(section, k, x),
              3
            );
          }
        }
      }
      // the cells of the other section are not in this block
      expect(Number.isNaN(b.values[(2 - first) * 2 * b.sub * n + c])).toBe(true);
    }
  });

  it('gives the layers their stress at the bottom, middle and top', () => {
    const c = raw.components.indexOf('SIXX');
    const n = raw.components.length;
    const depth: Record<number, number[]> = {
      6: [-0.5, -0.25, 0, 0, 0.25, 0.5],
      3: [-0.5, 0, 0.5],
    };
    for (const q of raw.cells.filter((x) => x.type === 'QU4')) {
      const first = q.sub === 6 ? 0 : 2;
      for (let e = 0; e < 2; e++) {
        for (let p = 0; p < q.perCell; p++) {
          depth[q.sub].forEach((zh, k) => {
            const v = q.values[(((first + e) * q.perCell + p) * q.sub + k) * n + c];
            expect(v / layer(zh)).toBeCloseTo(1, 8);
          });
        }
      }
    }
  });

  it('agrees with the printout of code_aster (sub.resu)', () => {
    // SIXX of the first cell, one line per point and sub-point
    const text = fs.readFileSync(path.join(DIR, 'sub.resu'), 'latin1');
    const printed = [...text.matchAll(/-?\d\.\d{5,}E[+-]\d+/g)].map((m) => Number(m[0]));
    const c = raw.components.indexOf('SIXX');
    const n = raw.components.length;
    const b = raw.cells.find((x) => x.sub === 6 && x.type === 'SE2')!;
    const first = Array.from({ length: 12 }, (_, k) => b.values[k * n + c]);
    const at = printed.findIndex((v) => Math.abs(v - first[0]) < 1e-3 * Math.abs(first[0]));
    expect(printed.slice(at, at + 12)).toEqual(first.map((v) => expect.closeTo(v, 1)));
  });

  it('refuses the ELNO stresses, which code_aster writes in the wrong places', async () => {
    const f = field('SIEF_ELNO');
    expect(f.unusable).toMatch(/SIEF_ELNO has sub-points/);
    // why: at the second node of the first beam, the file gives the second fibre of the first
    // node (M z / Iy - ... at x = 0) where the first fibre at x = 1 is expected
    const v = await readFieldValues(FILE, cat.mesh, f.name, f.steps[0].key);
    const c = v.components.indexOf('SIXX');
    const second = v.cells.find((x) => x.type === 'SE2')!.values[v.components.length + c];
    expect(second).toBeCloseTo(fibre(SIX, 1, 0), 3);
    expect(Math.abs(second - fibre(SIX, 0, 1))).toBeGreaterThan(1e6);
    // the generalised forces have no sub-point: they are kept
    expect(field('EFGE_ELNO').unusable).toBeUndefined();
    expect(field('SIEF_ELGA').unusable).toBeUndefined();
  });
});

describe('one value per point', () => {
  const read = async (sub: string, cases?: CaseRequest[]) => {
    const f = field('SIEF_ELGA');
    return (await readCases(FILE, cat.mesh, cases ?? [plain(f.name, f.steps[0].key)], sub))[0];
  };
  /** SIXX of a cell at its first point, whatever the block that holds it. */
  const at = (v: FieldValues, type: string, cell: number) =>
    v.cells
      .filter((x) => x.type === type)
      .map((x) => x.values[cell * x.perCell * v.components.length + v.components.indexOf('SIXX')])
      .filter((x) => !Number.isNaN(x));

  it('takes the maximum, the minimum, the largest and the skins', async () => {
    const x = (1 + GAUSS[0]) / 2;
    const six = SIX.map((_, k) => fibre(SIX, k, x));
    expect(at(await read('max'), 'SE2', 0)).toEqual([expect.closeTo(Math.max(...six), 3)]);
    expect(at(await read('min'), 'SE2', 0)).toEqual([expect.closeTo(Math.min(...six), 3)]);
    expect(at(await read('abs'), 'SE2', 0)).toEqual([expect.closeTo(Math.max(...six), 3)]);
    expect(at(await read('first'), 'QU4', 0)).toEqual([expect.closeTo(layer(-0.5), 3)]);
    expect(at(await read('last'), 'QU4', 2)).toEqual([expect.closeTo(layer(0.5), 3)]);
  });

  it('shows one sub-point on the cells of its section only', async () => {
    const id = field('SIEF_ELGA').subPoints!.find((l) => l.kind === 'fibres' && l.count === 4)!.id;
    const v = await read(`${id}#3`);
    const x = (1 + GAUSS[0]) / 2;
    expect(at(v, 'SE2', 2)).toEqual([expect.closeTo(fibre(FOUR, 3, x), 3)]);
    expect(at(v, 'SE2', 0)).toEqual([]);
    expect(at(v, 'QU4', 0)).toEqual([]);
    await expect(read('3')).rejects.toThrow(/unknown sub-point/);
  });

  it('combines before it takes the maximum', async () => {
    const f = field('SIEF_ELGA');
    const term = (k: number, coef: number) => ({ field: f.name, step: f.steps[k].key, coef });
    // case 2 is -0.5 x case 1: case 1 + 4 x case 2 = -1 x case 1
    const v = await read('max', [{ key: 'c', terms: [term(0, 1), term(1, 4)] }]);
    const x = (1 + GAUSS[0]) / 2;
    const six = SIX.map((_, k) => -fibre(SIX, k, x));
    expect(at(v, 'SE2', 0)).toEqual([expect.closeTo(Math.max(...six), 3)]);
    // the combination of the maxima would be another value
    const m1 = Math.max(...six.map((s) => -s));
    const m2 = Math.max(...six.map((s) => 0.5 * s));
    expect(Math.abs(m1 + 4 * m2 - Math.max(...six))).toBeGreaterThan(1e5);
  });
});
