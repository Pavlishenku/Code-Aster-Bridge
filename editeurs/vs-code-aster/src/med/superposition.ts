/**
 * Linear combinations of load cases, sum of c_i x case_i, and reduction of the sub-points
 * (fibres, layers) to one value per point. The combination comes first: a maximum over the
 * fibres is not linear.
 */
import type { CellValues, FieldValues } from './medResults';
import type { SubPointChoice } from './resultsTypes';

/**
 * Fields that are linear in the loads of a linear analysis. Invariants (SIEQ, EPEQ, SIPM),
 * internal variables, energies and Green strains are not: combining them has no meaning.
 */
const LINEAR =
  /^(DEPL|VITE|ACCE|REAC_NODA|FORC_NODA|TEMP|(EFGE|SIEF|SIGM|SIPO|DEGE|EPSI|FLUX)_(ELNO|ELGA|NOEU)|STRX_ELGA)$/;

export function isLinearQuantity(quantity: string): boolean {
  return LINEAR.test(quantity);
}

const cellKey = (c: CellValues) => `${c.type}/${c.perCell}/${c.layout ?? ''}`;

function addScaled(
  sum: Float64Array,
  values: Float64Array,
  coef: number,
  first: boolean,
  where: string
): void {
  if (sum.length !== values.length) {
    throw new Error(`the cases do not have the same support (${where})`);
  }
  for (let i = 0; i < sum.length; i++) {
    if (!first && Number.isNaN(sum[i]) !== Number.isNaN(values[i])) {
      throw new Error(
        `the cases are not defined on the same ${where}: a missing value cannot be taken for zero`
      );
    }
    sum[i] = first ? coef * values[i] : sum[i] + coef * values[i];
  }
}

/** Sum of c_i x values_i; all the terms must hold the same components on the same support. */
export function combine(
  terms: { coef: number; values: FieldValues }[],
  stepKey: string
): FieldValues {
  if (!terms.length) {
    throw new Error('empty combination');
  }
  const ref = terms[0].values;
  const out: FieldValues = {
    ...ref,
    stepKey,
    nodes: ref.nodes ? new Float64Array(ref.nodes.length) : undefined,
    cells: ref.cells.map((c) => ({ ...c, values: new Float64Array(c.values.length) })),
  };
  terms.forEach(({ coef, values }, k) => {
    if (!Number.isFinite(coef)) {
      throw new Error('a coefficient of the combination is not a number');
    }
    if (values.support !== ref.support || values.components.join() !== ref.components.join()) {
      throw new Error(`the cases do not hold the same components (${values.field}, ${ref.field})`);
    }
    if (Boolean(values.nodes) !== Boolean(ref.nodes) || values.cells.length !== ref.cells.length) {
      throw new Error(`the cases do not have the same support (${values.field}, ${ref.field})`);
    }
    if (out.nodes) {
      addScaled(out.nodes, values.nodes!, coef, k === 0, 'nodes');
    }
    for (const cell of out.cells) {
      const other = values.cells.find((c) => cellKey(c) === cellKey(cell));
      if (!other) {
        throw new Error(`the cases do not have the same support (cells ${cell.type})`);
      }
      addScaled(cell.values, other.values, coef, k === 0, 'cells');
    }
  });
  return out;
}

/** One value per point from the sub-points of a field; unchanged when it has none. */
export function reduceSubPoints(values: FieldValues, choice: SubPointChoice): FieldValues {
  if (!values.cells.some((c) => c.sub > 1)) {
    return values;
  }
  const ncomp = values.components.length;
  const cells = values.cells.map((c): CellValues => {
    if (c.sub === 1) {
      return c;
    }
    const pick = picker(choice, c);
    const n = c.values.length / c.sub;
    const out = new Float64Array(n);
    const list = new Float64Array(c.sub);
    for (let point = 0; point < n / ncomp; point++) {
      for (let comp = 0; comp < ncomp; comp++) {
        for (let k = 0; k < c.sub; k++) {
          list[k] = c.values[(point * c.sub + k) * ncomp + comp];
        }
        out[point * ncomp + comp] = pick(list);
      }
    }
    return { ...c, sub: 1, reduced: c.sub, values: out };
  });
  return { ...values, cells };
}

function picker(choice: SubPointChoice, cell: CellValues): (v: Float64Array) => number {
  const fold = (better: (a: number, b: number) => boolean) => (v: Float64Array) =>
    v.reduce((a, b) => (Number.isNaN(a) || better(b, a) ? b : a), NaN);
  switch (choice) {
    case 'max':
      return fold((b, a) => b > a);
    case 'min':
      return fold((b, a) => b < a);
    case 'abs':
      return fold((b, a) => Math.abs(b) > Math.abs(a));
    case 'first':
      return (v) => v[0];
    case 'last':
      return (v) => v[v.length - 1];
    default: {
      const at = choice.lastIndexOf('#');
      const rank = Number(choice.slice(at + 1));
      if (at < 0 || !Number.isInteger(rank) || rank < 0) {
        throw new Error(`unknown sub-point choice "${choice}"`);
      }
      // the cells of another section have no such sub-point: left undefined
      return cell.layout === choice.slice(0, at) ? (v) => v[rank] ?? NaN : () => NaN;
    }
  }
}
