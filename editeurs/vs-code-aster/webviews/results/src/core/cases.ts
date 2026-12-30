/**
 * What the viewer displays of a field: a step, or a linear combination of steps entered by
 * the user. A combination names its terms by result and order number, so that it holds for
 * every field those results carry.
 */
import type { CaseRequest, FieldInfo, FieldStep } from '../../../../src/med/resultsTypes';
import { isLinearQuantity } from '../../../../src/med/superposition';
import { formatValue } from './colors';

export interface Term {
  result: string;
  order: number;
  coef: number;
}

export interface Combination {
  name: string;
  terms: Term[];
}

export const SUPERPOSITION_NOTE =
  'Linear superposition of the stored results, sum of coefficient x case: valid for linear ' +
  'analyses only. Meaningless for nonlinear results (STAT_NON_LINE, contact, cables, ' +
  'large displacements, plasticity).';

function check(f: FieldInfo): void {
  if (f.unusable) {
    throw new Error(f.unusable);
  }
}

export function stepCase(f: FieldInfo, step: FieldStep): CaseRequest {
  check(f);
  return { key: step.key, terms: [{ field: f.name, step: step.key, coef: 1 }] };
}

/** The request for a combination of one field (code_aster name, e.g. EFGE_ELNO). */
export function combinationCase(
  combination: Combination,
  fields: FieldInfo[],
  quantity: string
): CaseRequest {
  const name = combination.name || 'combination';
  if (!isLinearQuantity(quantity)) {
    throw new Error(`${name}: ${quantity} is not linear in the loads, it cannot be combined`);
  }
  if (!combination.terms.length) {
    throw new Error(`${name}: no term`);
  }
  const terms = combination.terms.map((t) => {
    if (!Number.isFinite(t.coef)) {
      throw new Error(`${name}: a coefficient is not a number`);
    }
    const f = fields.find((x) => x.result === t.result && x.quantity === quantity);
    if (!f) {
      throw new Error(`${name}: ${t.result} has no field ${quantity}`);
    }
    check(f);
    const step = f.steps.find((s) => s.order === t.order);
    if (!step) {
      throw new Error(`${name}: ${t.result} ${quantity} has no order ${t.order}`);
    }
    return { field: f.name, step: step.key, coef: t.coef };
  });
  return { key: `combination ${name}`, terms };
}

/** Identity of the values a request gives, whatever its key: for the cache. */
export function caseId(c: CaseRequest): string {
  return c.terms.map((t) => `${t.coef}*${t.field}@${t.step}`).join('+');
}

/** "1.35 x G(1) + 1.5 x Q(2)", the order number between brackets. */
export function formula(combination: Combination): string {
  return combination.terms
    .map((t, k) => {
      const sign = t.coef < 0 ? '- ' : k ? '+ ' : '';
      return `${sign}${Math.abs(t.coef)} x ${t.result}(${t.order})`;
    })
    .join(' ');
}

export function stepLabel(step: FieldStep, timed: boolean): string {
  return `order ${step.order}${timed ? `, t = ${formatValue(step.time)}` : ''}`;
}

/** Combinations read back from the workspace state, whatever is stored there. */
export function parseCombinations(stored: unknown): Combination[] {
  if (!Array.isArray(stored)) {
    return [];
  }
  return stored
    .filter((c) => c && typeof c.name === 'string' && Array.isArray(c.terms))
    .map((c) => ({
      name: c.name as string,
      terms: (c.terms as Term[])
        .filter((t) => t && typeof t.result === 'string' && Number.isFinite(t.order))
        // an unfinished coefficient is stored as null by JSON
        .map((t) => ({ result: t.result, order: t.order, coef: t.coef ?? NaN })),
    }));
}
