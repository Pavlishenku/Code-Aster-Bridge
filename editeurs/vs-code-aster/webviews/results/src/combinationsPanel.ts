/** Editor of the linear combinations: a name, then coefficient x result (order number). */
import type { FieldInfo } from '../../../src/med/resultsTypes';
import { SUPERPOSITION_NOTE } from './core/cases';
import type { Combination, Term } from './core/cases';

interface Context {
  fields(): FieldInfo[];
  /** result and order shown now: the first term of a new combination */
  current(): { result: string; order: number } | undefined;
  /** the list or a definition changed */
  changed(): void;
}

export class CombinationsPanel {
  public list: Combination[] = [];
  private readonly rows = document.getElementById('comboRows')!;

  constructor(private readonly ctx: Context) {
    document.getElementById('comboNote')!.textContent = SUPERPOSITION_NOTE;
    document.getElementById('addCombo')!.addEventListener('click', () => {
      this.list.push({ name: this.freeName(), terms: [this.newTerm()] });
      this.changed();
    });
  }

  private freeName(): string {
    let k = this.list.length + 1;
    while (this.list.some((c) => c.name === `COMB${k}`)) {
      k++;
    }
    return `COMB${k}`;
  }

  private newTerm(): Term {
    const at = this.ctx.current();
    return { result: at?.result ?? '', order: at?.order ?? 1, coef: 1 };
  }

  /** A row or a term was added or removed. */
  private changed(): void {
    this.render();
    this.ctx.changed();
  }

  // An edited field is not redrawn: the change is told when the field is left, so that
  // redrawing would remove the button being clicked or the field being entered.

  /** Orders of a result, over all its fields. */
  private orders(result: string): number[] {
    const all = this.ctx
      .fields()
      .filter((f) => f.result === result)
      .flatMap((f) => f.steps.map((s) => s.order));
    return [...new Set(all)].sort((a, b) => a - b);
  }

  public render(): void {
    this.rows.replaceChildren(...this.list.map((c, k) => this.row(c, k)));
  }

  private row(c: Combination, k: number): HTMLElement {
    const row = element('div', { className: 'combo' });
    const name = element('input', { type: 'text', className: 'name', value: c.name });
    name.title = 'Name of the combination';
    name.addEventListener('change', () => {
      // the name identifies the combination in the lists
      const wanted = name.value.trim();
      const taken = this.list.some((x) => x !== c && x.name === wanted);
      c.name = wanted && !taken ? wanted : this.freeName();
      name.value = c.name;
      this.ctx.changed();
    });
    row.append(name, '=');
    c.terms.forEach((t, i) => row.append(this.term(c, t, i)));
    const add = element('button', { textContent: '+', title: 'Add a term' });
    add.addEventListener('click', () => {
      c.terms.push(this.newTerm());
      this.changed();
    });
    const remove = element('button', { textContent: 'Delete' });
    remove.title = `Delete ${c.name}`;
    remove.addEventListener('click', () => {
      this.list.splice(k, 1);
      this.changed();
    });
    row.append(add, remove);
    return row;
  }

  private term(c: Combination, t: Term, i: number): HTMLElement {
    const box = element('span', { className: 'term' });
    const coef = element('input', { type: 'number', className: 'coef', step: 'any' });
    coef.value = Number.isFinite(t.coef) ? String(t.coef) : '';
    coef.title = 'Coefficient';
    coef.addEventListener('input', () => {
      t.coef = coef.value === '' ? NaN : Number(coef.value);
    });
    coef.addEventListener('change', () => this.ctx.changed());
    const result = element('select', { title: 'Result' });
    const names = [...new Set(this.ctx.fields().map((f) => f.result))].filter(
      (r) => r !== 'RepLocal'
    );
    result.append(...names.map((r) => element('option', { value: r, textContent: r })));
    result.value = t.result;
    const order = element('input', { type: 'number', className: 'order' });
    const showOrder = () => {
      const orders = this.orders(t.result);
      order.value = String(t.order);
      order.title = `Order number (${orders[0]} to ${orders[orders.length - 1]})`;
    };
    showOrder();
    result.addEventListener('change', () => {
      t.result = result.value;
      const orders = this.orders(t.result);
      t.order = orders.includes(t.order) ? t.order : (orders[0] ?? 1);
      showOrder();
      this.ctx.changed();
    });
    order.addEventListener('input', () => {
      t.order = Number(order.value);
    });
    order.addEventListener('change', () => this.ctx.changed());
    box.append(...(i ? ['+'] : []), coef, 'x', result, 'order', order);
    if (c.terms.length > 1) {
      const drop = element('button', { textContent: '\u2212', title: 'Remove this term' });
      drop.addEventListener('click', () => {
        c.terms.splice(i, 1);
        this.changed();
      });
      box.append(drop);
    }
    return box;
  }
}

function element<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  props: Partial<HTMLElementTagNameMap[K]>
): HTMLElementTagNameMap[K] {
  return Object.assign(document.createElement(tag), props);
}
