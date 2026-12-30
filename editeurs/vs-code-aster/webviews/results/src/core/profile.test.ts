/**
 * Unfolded diagrams against statics. chain.rmed holds the same bent cantilever twice (mast,
 * inclined leg, arm): every bar of the group DROIT runs from the clamp to the tip, three
 * bars of MIXTE run backwards and its cells are numbered out of order. The structure is
 * statically determinate: the forces at a cut come from the loads beyond it.
 */
import { describe, it, expect, beforeAll } from 'vitest';
import { loadFixture } from '../../../../tests/fixtures/results/load';
import type { Fixture } from '../../../../tests/fixtures/results/load';
import type { FieldPayload } from '../../../../src/med/resultsTypes';
import { defaultAxes } from './beam';
import { chainFromBeams, chainThroughNodes, reverseChain } from './chain';
import type { Chain } from './chain';
import { buildScene } from './model';
import type { Scene } from './model';
import { envelopeProfile, plotsDownwards, profile, profileCsv, readAt } from './profile';
import { renderProfile, PAPER } from './profileSvg';
import { cross, dot, norm, sub } from './vec';
import type { Vec3 } from './vec';

let fx: Fixture;
let scene: Scene;
beforeAll(async () => {
  fx = await loadFixture('chain.rmed');
  scene = buildScene(fx.cat.mesh);
});

const COMPONENTS = ['N', 'VY', 'VZ', 'MT', 'MFY', 'MFZ'];
const LEGS = [4, 2 * Math.hypot(1.5, 1), 4];

function group(name: string): Chain {
  const g = scene.cellGroups.indexOf(name);
  return chainFromBeams(
    scene,
    scene.beams.filter((b) => b.groups.includes(g))
  );
}

/** Loads of chain.comm in the plane of a copy (y = 0): G, and Q at its first instant. */
const LOADS: Record<string, [Vec3, Vec3][]> = {
  RESG: [
    [
      [7, 0, 6],
      [0, 0, -1e4],
    ],
    [
      [1.5, 0, 5],
      [3e3, 0, 0],
    ],
  ],
  RESQ: [
    [
      [7, 0, 6],
      [0, 2e3, 0],
    ],
  ],
};

/**
 * Forces of the far part on the near part at a node of the path, for the bar from `a` to
 * `b`, in the local axes of a bar meshed from `a` to `b`: resultant and moment.
 */
function statics(loads: [Vec3, Vec3][], path: Vec3[], bar: number, end: 0 | 1): number[] {
  const at = path[bar + end];
  const axes = defaultAxes(path[bar], path[bar + 1]);
  let r: Vec3 = [0, 0, 0];
  let m: Vec3 = [0, 0, 0];
  for (const [p, f] of loads) {
    // loads applied beyond the bar: at the node of its far end or further
    if (path.findIndex((q) => norm(sub(q, p)) < 1e-9) > bar) {
      const c = cross(sub(p, at), f);
      r = [r[0] + f[0], r[1] + f[1], r[2] + f[2]];
      m = [m[0] + c[0], m[1] + c[1], m[2] + c[2]];
    }
  }
  const { x, y, z } = axes;
  return [dot(r, x), dot(r, y), dot(r, z), dot(m, x), dot(m, y), dot(m, z)];
}

const PATH: Vec3[] = [
  [0, 0, 0],
  [0, 0, 2],
  [0, 0, 4],
  [1.5, 0, 5],
  [3, 0, 6],
  [5, 0, 6],
  [7, 0, 6],
];

describe('chain of bars', () => {
  it('orders the cells of a group whatever their numbers and directions', () => {
    const c = group('MIXTE');
    // nodes A0..A6 are the first seven of the mesh
    expect(c.nodes).toEqual([0, 1, 2, 3, 4, 5, 6]);
    expect(c.links.map((k) => k.reversed)).toEqual([false, true, false, true, true, false]);
    expect(c.length).toBeCloseTo(LEGS[0] + LEGS[1] + LEGS[2], 12);
    expect(c.links.map((k) => k.start)).toEqual(
      [0, 2, 4, 4 + LEGS[1] / 2, 4 + LEGS[1], 6 + LEGS[1]].map((v) => expect.closeTo(v, 12))
    );
  });

  it('joins picked nodes, in the order they are picked', () => {
    const c = chainThroughNodes(scene, [6, 2]);
    expect(c.nodes).toEqual([6, 5, 4, 3, 2]);
    expect(chainThroughNodes(scene, [3, 6, 4]).nodes).toEqual([3, 4, 5, 6, 5, 4]);
    expect(reverseChain(c).nodes).toEqual([2, 3, 4, 5, 6]);
    expect(() => chainThroughNodes(scene, [0, 9])).toThrow(/no path/);
    expect(() => chainThroughNodes(scene, [4])).toThrow(/start node/);
  });

  it('takes the shortest way round a loop, and says when bars do not form a line', () => {
    // four bars in a loop, 4 long by node 0 and longer by node 2, with a tail at node 3
    const coords = [0, 0, 0, 3, 0, 0, 3, 0, 2, 0, 0, 1, 0, 0, 2];
    const conn = [0, 1, 1, 2, 2, 3, 3, 0, 3, 4];
    const mesh = {
      name: 'loop',
      coords,
      cellGroups: [],
      blocks: [
        {
          type: 'SE2',
          dim: 1,
          nodesPerCell: 2,
          corners: 2,
          count: 5,
          conn,
          numbers: [1, 2, 3, 4, 5],
          groups: [[], [], [], [], []],
        },
      ],
    };
    const loop = buildScene(mesh);
    expect(chainThroughNodes(loop, [1, 3]).nodes).toEqual([1, 0, 3]);
    expect(chainThroughNodes(loop, [1, 3]).length).toBe(4);
    expect(() => chainFromBeams(loop, loop.beams)).toThrow(/branch at node #4/);
    const closed = chainFromBeams(loop, loop.beams.slice(0, 4));
    expect(closed.nodes).toEqual([0, 1, 2, 3, 0]);
    expect(() => chainFromBeams(loop, [loop.beams[0], loop.beams[2]])).toThrow(/separate/);
  });
});

describe('unfolded diagram', () => {
  it.each(['MIXTE', 'DROIT'])('gives the statics of the cantilever along %s', async (name) => {
    const chain = group(name);
    for (const result of ['RESG', 'RESQ']) {
      const f = (await fx.series(result, 'EFGE_ELNO'))[0];
      COMPONENTS.forEach((comp, k) => {
        const pieces = profile(chain, f, fx.cat.mesh, f.components.indexOf(comp));
        expect(pieces).toHaveLength(6);
        pieces.forEach((piece, bar) => {
          expect(piece.points.map((p) => p.x)).toEqual([
            expect.closeTo(piece.link.start, 12),
            expect.closeTo(piece.link.start + piece.link.beam.axes.length, 12),
          ]);
          ([0, 1] as const).forEach((end) => {
            const exact = statics(LOADS[result], PATH, bar, end)[k];
            expect(piece.points[end].value, `${result} ${comp} bar ${bar + 1}`).toBeCloseTo(
              exact,
              5
            );
          });
        });
      });
    }
  });

  it('turns with the direction of the chain as code_aster does for a turned mesh', async () => {
    // read from the tip to the clamp, the forces are those of the clamp side on the tip side
    const chain = reverseChain(group('MIXTE'));
    const f = (await fx.series('RESG', 'EFGE_ELNO'))[0];
    const at = (comp: string) => profile(chain, f, fx.cat.mesh, f.components.indexOf(comp))[0];
    // arm from the tip at x = 7 to x = 5: VZ = +P seen from the other side, MFY = P (7 - x)
    expect(at('VZ').points[0].value).toBeCloseTo(1e4, 5);
    expect(at('MFY').points.map((p) => p.value)).toEqual([
      expect.closeTo(0, 5),
      expect.closeTo(2e4, 5),
    ]);
  });

  it('keeps the jump of the forces at a loaded node and reads both sides', async () => {
    const chain = group('MIXTE');
    const f = (await fx.series('RESG', 'EFGE_ELNO'))[0];
    const n = profile(chain, f, fx.cat.mesh, f.components.indexOf('N'));
    const node = 4 + LEGS[1] / 2; // A3, where FX = 3e3 is applied
    const both = readAt(n, node + 0.05, 0.1);
    expect(both.map((r) => r.link.beam.number)).toEqual([3, 4].map((k) => cell(k)));
    const c = 1.5 / Math.hypot(1.5, 1);
    expect(both[0].value - both[1].value).toBeCloseTo(3e3 * c, 5);
    // inside the arm: linear moment, P (7 - x) at x = 3.5
    const m = profile(chain, f, fx.cat.mesh, f.components.indexOf('MFY'));
    const one = readAt(m, 4 + LEGS[1] + 0.5);
    expect(one).toHaveLength(1);
    expect(one[0].value).toBeCloseTo(1e4 * 3.5, 5);
    // that bar runs from A5 to A4: a quarter of the way in the chain is 0.75 on the bar
    expect(one[0].s).toBeCloseTo(0.75, 12);
  });

  it('takes the envelope after the change of sign of the reversed bars', async () => {
    const chain = group('MIXTE');
    const steps = await fx.series('RESQ', 'EFGE_ELNO'); // factors 1 and -0.5
    const k = steps[0].components.indexOf('MFZ');
    const env = envelopeProfile(steps.map((s) => profile(chain, s, fx.cat.mesh, k)));
    env.max.forEach((piece, bar) => {
      const v = statics(LOADS.RESQ, PATH, bar, 0)[5];
      expect(piece.points[0].value).toBeCloseTo(Math.max(v, -0.5 * v), 5);
      expect(env.min[bar].points[0].value).toBeCloseTo(Math.min(v, -0.5 * v), 5);
      if (Math.abs(v) > 1) {
        expect(env.maxCase[bar][0]).toBe(v > 0 ? 0 : 1);
        expect(env.minCase[bar][0]).toBe(v > 0 ? 1 : 0);
      }
    });
  });

  it('draws displacements in global axes, exact cubic between the nodes', async () => {
    const chain = group('MIXTE');
    const f = (await fx.series('RESQ', 'DEPL'))[0];
    const dy = profile(chain, f, fx.cat.mesh, f.components.indexOf('DY'));
    expect(dy[1].points).toHaveLength(11);
    // the tip load F along Y bends the mast alone about X, with the moment F (6 - z):
    // v = F z^2 (3 x 6 - z) / (6 E I), I = 0.4 x 0.2^3 / 12 (default axes: y horizontal)
    const EI = (2e11 * 0.4 * 0.2 ** 3) / 12;
    for (const p of dy[0].points.concat(dy[1].points)) {
      expect(p.value).toBeCloseTo((2e3 * p.x ** 2 * (18 - p.x)) / (6 * EI), 12);
    }
  });

  const cell = (k: number) => {
    // rank of Mk in the order MIXTE is numbered in chain.comm
    return ['M5', 'M2', 'M6', 'M1', 'M4', 'M3'].indexOf(`M${k}`) + 1;
  };
});

describe('table and drawing', () => {
  let f: FieldPayload;
  beforeAll(async () => {
    f = (await fx.series('RESG', 'EFGE_ELNO'))[0];
  });

  it('writes both sides of every node, with the units and the decimal comma', () => {
    const chain = chainThroughNodes(scene, [4, 6]);
    const pieces = profile(chain, f, fx.cat.mesh, f.components.indexOf('MFY'));
    const options = { separator: ';', decimalComma: true, lengthUnit: 'm', factor: 1e-3 };
    const rows = profileCsv([{ title: 'MFY (kN.m)', pieces }], options)
      .trimEnd()
      .split('\r\n')
      .map((r) => r.split(';'));
    expect(rows[0]).toEqual(['abscissa (m)', 'cell', 'node', 'MFY (kN.m)']);
    // the arm: 40 kN.m at A4, 20 at A5 on both bars, 0 at the tip
    expect(rows.slice(1).map((r) => [r[0], r[2]])).toEqual([
      ['0', '5'],
      ['2', '6'],
      ['2', '6'],
      ['4', '7'],
    ]);
    const values = rows.slice(1).map((r) => Number(r[3].replace(',', '.')));
    expect(values).toEqual([40, 20, 20, 0].map((v) => expect.closeTo(v, 8)));
    expect(profileCsv([{ title: 'x', pieces }], { ...options, factor: 0.123 })).toMatch(
      /;4920(,\d+)?\r\n/
    );
    const note = { title: 'case', at: () => 'ELU; "a"' };
    expect(profileCsv([{ title: 'x', pieces, note }], options)).toContain(';"ELU; ""a"""\r\n');
  });

  it('puts the tension side as the 3D diagrams do: MFY up, MFZ down', () => {
    const chain = group('MIXTE');
    const plot = (component: string) =>
      renderProfile({
        width: 800,
        height: 300,
        title: '<MFY & MFZ>',
        component,
        series: [profile(chain, f, fx.cat.mesh, f.components.indexOf(component))],
        chain,
        yLabel: component,
        xLabel: 'x',
        theme: PAPER,
      });
    expect(plotsDownwards('MFZ')).toBe(true);
    const mfy = plot('MFY');
    expect(mfy.toY(1e4)).toBeLessThan(mfy.toY(0)); // pixels go down
    const mfz = plot('MFZ');
    expect(mfz.toY(1)).toBeGreaterThan(mfz.toY(0));
    expect(mfy.svg).toContain('&lt;MFY &amp; MFZ&gt;');
    // the largest moment, 1e4 x 7 + 3e3 x 5 = 85000 at the clamp, is labelled
    expect(mfy.svg).toContain('>85000</text>');
  });
});
