/**
 * Largest and smallest values of a component over the structure and over several cases,
 * among the stored values: every Gauss point of a plate counts, not their mean.
 */
import type { FieldPayload, MeshPayload } from '../../../../src/med/resultsTypes';
import { beamValues, faceStored, nodeValue } from './model';
import type { Beam, Face, Scene } from './model';

export type Place =
  | { kind: 'node'; node: number }
  | { kind: 'beam'; beam: Beam; s: number }
  | { kind: 'face'; face: Face };

export interface Extreme {
  value: number;
  place: Place;
  /** index of the case that gives the value */
  index: number;
}

export function extremes(
  scene: Scene,
  mesh: MeshPayload,
  cases: FieldPayload[],
  comp: number
): { max: Extreme; min: Extreme } | undefined {
  let max: Extreme | undefined;
  let min: Extreme | undefined;
  cases.forEach((f, index) => {
    const take = (value: number, place: () => Place) => {
      if (!Number.isFinite(value)) {
        return;
      }
      if (!max || value > max.value) {
        max = { value, place: place(), index };
      }
      if (!min || value < min.value) {
        min = { value, place: place(), index };
      }
    };
    if (f.support === 'NODE') {
      scene.usedNodes.forEach((n) =>
        take(nodeValue(f, n, comp), () => ({ kind: 'node', node: n }))
      );
      return;
    }
    for (const beam of scene.beams) {
      for (const p of beamValues(f, mesh, beam, comp)) {
        take(p.value, () => ({ kind: 'beam', beam, s: p.s }));
      }
    }
    for (const face of scene.faces) {
      faceStored(f, face, comp).forEach((v) => take(v, () => ({ kind: 'face', face })));
    }
  });
  if (!max || !min) {
    return undefined;
  }
  // as in the view: a trace of rounding beside the other extreme is a zero
  const noise = 1e-9 * Math.max(Math.abs((max as Extreme).value), Math.abs((min as Extreme).value));
  const clean = (e: Extreme): Extreme => (Math.abs(e.value) < noise ? { ...e, value: 0 } : e);
  return { max: clean(max), min: clean(min) };
}
