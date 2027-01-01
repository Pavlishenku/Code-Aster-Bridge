/**
 * Results viewer of bar and plate structures: the webview side. The extension host reads
 * the MED file (src/ResultsViewer.ts) and answers the requests posted here.
 */
import './style.css';
import type {
  CaseRequest,
  CatalogPayload,
  FieldInfo,
  FieldPayload,
} from '../../../src/med/resultsTypes';
import { isLinearQuantity } from '../../../src/med/superposition';
import { CombinationsPanel } from './combinationsPanel';
import { combinationCase, parseCombinations, stepCase, stepLabel } from './core/cases';
import type { Combination } from './core/cases';
import { formatValue } from './core/colors';
import { extremes } from './core/extremes';
import { buildScene, envelope, localYOf, nodeMotion } from './core/model';
import type { Scene } from './core/model';
import type { PlotTheme } from './core/profileSvg';
import { reportHtml } from './core/report';
import type { ReportRow } from './core/report';
import { lengthUnit, unitOf, withUnit } from './core/units';
import type { Unit, UnitSystem } from './core/units';
import { basis, fitCamera, preferredView, standardView } from './core/view';
import type { Camera, ViewName } from './core/view';
import { clearCache, connect, copy, fetchCases, save, storeCombinations } from './host';
import { ProfilePanel } from './profilePanel';
import type { Shown } from './profilePanel';
import { draw, drawSeries, maxAbs, pick, valueAt, valueRange } from './render';
import type { DrawState, HitIndex, LabelMode, Picked, Representation, Theme } from './render';
import type { Vec3 } from './core/vec';

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const ui = {
  result: $<HTMLSelectElement>('result'),
  field: $<HTMLSelectElement>('field'),
  comp: $<HTMLSelectElement>('comp'),
  step: $<HTMLSelectElement>('step'),
  stepRange: $<HTMLInputElement>('stepRange'),
  sub: $<HTMLSelectElement>('sub'),
  subLabel: $<HTMLLabelElement>('subLabel'),
  envelope: $<HTMLSelectElement>('envelope'),
  deformed: $<HTMLInputElement>('deformed'),
  ampl: $<HTMLInputElement>('ampl'),
  animate: $<HTMLInputElement>('animate'),
  labels: $<HTMLSelectElement>('labels'),
  diag: $<HTMLInputElement>('diag'),
  axes: $<HTMLInputElement>('axes'),
  nodes: $<HTMLInputElement>('nodes'),
  fit: $<HTMLButtonElement>('fit'),
  canvas: $<HTMLCanvasElement>('view'),
  tip: $<HTMLDivElement>('tip'),
  status: $<HTMLDivElement>('status'),
  evo: $<HTMLDivElement>('evo'),
  series: $<HTMLCanvasElement>('series'),
  closeEvo: $<HTMLButtonElement>('closeEvo'),
  units: $<HTMLSelectElement>('units'),
  combos: $<HTMLDivElement>('combos'),
  showCombos: $<HTMLButtonElement>('showCombos'),
  export: $<HTMLDivElement>('export'),
  showExport: $<HTMLButtonElement>('showExport'),
  exportScale: $<HTMLSelectElement>('exportScale'),
  exportPaper: $<HTMLInputElement>('exportPaper'),
};

let catalog: CatalogPayload | undefined;
let scene: Scene | undefined;
let cam: Camera | undefined;
/** the whole structure is in view: no pan nor zoom since the last fit */
let framed = false;
let hits: HitIndex | undefined;
let current: FieldPayload | undefined;
let deform: FieldPayload | undefined;
/** min and max over several cases, with the cases themselves */
interface Envelope {
  min: FieldPayload;
  max: FieldPayload;
  cases: FieldPayload[];
  labels: string[];
  labelsFr: string[];
}
let env: Envelope | undefined;
let representation: Representation = 'colors';
let picked: Picked | undefined;
let hovered: Picked | undefined;
let phase = 0;
let animating = false;

function setStatus(text: string, error = false): void {
  ui.status.textContent = text;
  ui.status.style.color = error ? 'var(--vscode-errorForeground, #e55)' : '';
}

// ---------------------------------------------------------------- selections

const DISPLACEMENTS = new Set(['DEPL', 'VITE', 'ACCE']);

function fieldsOf(result: string): FieldInfo[] {
  return catalog!.fields.filter((f) => f.result === result);
}

function selectedField(): FieldInfo | undefined {
  return catalog?.fields.find((f) => f.name === ui.field.value);
}

function representationOf(f: FieldInfo): Representation {
  const vector = f.components.includes('DX');
  if (f.support !== 'NODE') {
    return 'diagram';
  }
  if (vector && DISPLACEMENTS.has(f.quantity)) {
    return 'deformed';
  }
  return vector ? 'arrows' : 'colors';
}

function options(select: HTMLSelectElement, items: [string, string][], keep = true): void {
  const old = select.value;
  select.replaceChildren(
    ...items.map(([value, text]) => {
      const o = document.createElement('option');
      o.value = value;
      o.textContent = text;
      return o;
    })
  );
  if (keep && items.some(([v]) => v === old)) {
    select.value = old;
  }
}

const SUB_TEXTS = {
  fibres: ['fibres', 'fibre', 'fibres', 'fibre'],
  layers: ['layer points', 'layer', 'points des couches', 'couche'],
  pipe: ['section points', 'point', 'points de la section', 'point'],
  points: ['sub-points', 'sub-point', 'sous-points', 'sous-point'],
};

/** Choices among the sub-points of a field, [value, English text, French text]. */
function subPointChoices(f: FieldInfo): [string, string, string][] {
  const layouts = f.subPoints ?? [];
  if (!layouts.length) {
    return [];
  }
  const mixed = layouts.some((l) => l.kind !== layouts[0].kind);
  const [many, , manyFr] = SUB_TEXTS[mixed ? 'points' : layouts[0].kind];
  const out: [string, string, string][] = [
    ['max', `max of the ${many}`, `maximum sur les ${manyFr}`],
    ['min', `min of the ${many}`, `minimum sur les ${manyFr}`],
    ['abs', `largest |value| of the ${many}`, `plus grande valeur absolue sur les ${manyFr}`],
  ];
  if (layouts.every((l) => l.kind === 'layers')) {
    out.push(['first', 'bottom skin', 'peau inférieure'], ['last', 'top skin', 'peau supérieure']);
  }
  for (const l of layouts) {
    const [, one, , oneFr] = SUB_TEXTS[l.kind];
    const where = layouts.length > 1 ? ` [${l.section || l.id}]` : '';
    for (let k = 0; k < l.count; k++) {
      const at = l.positions?.[k].map(formatValue);
      let en = `${one} ${k + 1}`;
      let fr = `${oneFr} ${k + 1}`;
      if (l.kind === 'layers') {
        const layer = Math.floor(k / 3) + 1;
        en = `layer ${layer} ${['bottom', 'middle', 'top'][k % 3]}`;
        fr = `couche ${layer} ${['bas', 'milieu', 'haut'][k % 3]}`;
      } else if (l.kind === 'fibres' && at) {
        en += ` (y = ${at[0]}, z = ${at[1]})`;
        fr += ` (y = ${at[0]}, z = ${at[1]})`;
      }
      out.push([`${l.id}#${k}`, en + where, fr + where]);
    }
  }
  return out;
}

/** The combination selected in the list of steps, if one is. */
function selectedCombination(): Combination | undefined {
  const v = ui.step.value;
  return v.startsWith('c') ? combos.list[Number(v.slice(1))] : undefined;
}

/** Order number of the step shown, or of the last one before a combination was chosen. */
function shownStep(f: FieldInfo) {
  return f.steps[Number(ui.stepRange.value)] ?? f.steps[0];
}

const timed = (f: FieldInfo) => f.steps.some((s) => s.time !== 0);
const inFrench = (label: string) => label.replace(/^order /, 'ordre ');

function fillSteps(f: FieldInfo, keep: boolean): void {
  const steps = f.steps.map((s, i): [string, string] => [
    String(i),
    `${s.order}${timed(f) ? `  (t = ${formatValue(s.time)})` : ''}`,
  ]);
  const linear = isLinearQuantity(f.quantity);
  const own = linear ? combos.list.map((c, i): [string, string] => [`c${i}`, c.name]) : [];
  options(ui.step, [...steps, ...own], keep);
  ui.envelope.options[1].disabled = f.steps.length < 2;
  ui.envelope.options[2].disabled = own.length < 1;
  ui.envelope.disabled = representation === 'deformed';
  if (ui.envelope.disabled || ui.envelope.selectedOptions[0]?.disabled) {
    ui.envelope.value = '';
  }
}

function fillFields(): void {
  options(
    ui.field,
    fieldsOf(ui.result.value).map((f) => [f.name, f.quantity])
  );
  fillField();
}

function fillField(): void {
  const f = selectedField();
  if (!f) {
    return;
  }
  representation = representationOf(f);
  options(
    ui.comp,
    f.components.map((c, i) => [String(i), c])
  );
  const subs = subPointChoices(f);
  ui.subLabel.hidden = !subs.length;
  options(
    ui.sub,
    subs.map(([v, text]) => [v, text])
  );
  ui.stepRange.max = String(f.steps.length - 1);
  ui.stepRange.value = '0';
  ui.stepRange.disabled = f.steps.length < 2;
  fillSteps(f, false);
  ui.deformed.checked = representation === 'deformed';
  picked = undefined;
  ui.evo.hidden = true;
  void loadStep(true);
}

/** Displacements of what is shown (step or combination), for the deformed shape. */
function displacementFor(f: FieldInfo): CaseRequest | undefined {
  const combination = selectedCombination();
  if (combination) {
    try {
      return combinationCase(combination, catalog!.fields, 'DEPL');
    } catch {
      return undefined; // a result of the combination has no DEPL
    }
  }
  const own = DISPLACEMENTS.has(f.quantity) && f.support === 'NODE';
  const d = own ? f : fieldsOf(f.result).find((x) => x.quantity === 'DEPL');
  const s = d?.steps.find((x) => x.order === shownStep(f).order);
  return d && s ? stepCase(d, s) : undefined;
}

/** Amplification that shows the largest displacement over the steps at a tenth of the structure. */
function autoAmplification(list: FieldPayload[]): number {
  let m = 0;
  for (const d of list) {
    for (const n of scene!.usedNodes) {
      const mo = nodeMotion(d, n);
      if (mo) {
        m = Math.max(m, Math.hypot(...mo.u));
      }
    }
  }
  if (!(m > 0)) {
    return 1;
  }
  return Number(((0.1 * scene!.size) / m).toPrecision(1));
}

/** The translation component with the largest value: the one a mode or a deflection shows. */
function dominantTranslation(d: FieldPayload): number {
  let best = Math.max(0, d.components.indexOf('DZ'));
  let top = -1;
  for (const name of ['DX', 'DY', 'DZ']) {
    const k = d.components.indexOf(name);
    if (k < 0) {
      continue;
    }
    for (const n of scene!.usedNodes) {
      const v = Math.abs(d.nodes?.[n * d.components.length + k] ?? 0);
      if (v > top) {
        top = v;
        best = k;
      }
    }
  }
  return best;
}

/** Results with at most this many steps are read whole when selected (scales, envelope). */
const WHOLE = 2000;
/** All the steps of the selected field, when read whole. */
let allSteps: FieldPayload[] | undefined;

let refMemo: { steps: FieldPayload[]; comp: number; value: number } | undefined;
function referenceOf(comp: number): number | undefined {
  if (!allSteps || !scene || !catalog) {
    return undefined;
  }
  if (refMemo?.steps !== allSteps || refMemo.comp !== comp) {
    refMemo = {
      steps: allSteps,
      comp,
      value: maxAbs({ scene, mesh: catalog.mesh, comp }, allSteps),
    };
  }
  return refMemo.value;
}

/** What the step list and the envelope list ask for, with names in English and in French. */
function requested(f: FieldInfo): { shown: CaseRequest; label: string; over: CaseRequest[] } {
  const combination = selectedCombination();
  const over =
    ui.envelope.value === 'steps'
      ? f.steps.map((s) => stepCase(f, s))
      : ui.envelope.value === 'combinations'
        ? combos.list.map((c) => combinationCase(c, catalog!.fields, f.quantity))
        : [];
  return {
    shown: combination
      ? combinationCase(combination, catalog!.fields, f.quantity)
      : stepCase(f, shownStep(f)),
    label: combination ? combination.name : stepLabel(shownStep(f), timed(f)),
    over,
  };
}

let loading = 0;
let shownLabel = '';
async function loadStep(resetAmplification = false): Promise<void> {
  const f = selectedField();
  if (!f || !scene) {
    return;
  }
  const ticket = ++loading;
  try {
    setStatus('Reading...');
    const want = requested(f);
    const sub = ui.subLabel.hidden ? '' : ui.sub.value;
    if (resetAmplification) {
      allSteps =
        f.steps.length <= WHOLE
          ? await fetchCases(
              f.steps.map((s) => stepCase(f, s)),
              sub
            )
          : undefined;
    }
    const [values] = await fetchCases([want.shown], sub);
    const src = ui.deformed.checked ? displacementFor(f) : undefined;
    const d = src ? (await fetchCases([src], ''))[0] : undefined;
    const own = src?.terms[0].field === f.name;
    let e: Envelope | undefined;
    if (want.over.length) {
      const cases = await fetchCases(want.over, sub);
      const labels =
        ui.envelope.value === 'steps'
          ? f.steps.map((s) => stepLabel(s, timed(f)))
          : combos.list.map((c) => c.name);
      e = { ...envelope(cases), cases, labels, labelsFr: labels.map(inFrench) };
    }
    if (ticket !== loading) {
      return;
    }
    current = values;
    deform = d;
    env = e;
    shownLabel = want.label;
    if (d && (resetAmplification || !Number(ui.ampl.value))) {
      ui.ampl.value = String(autoAmplification(own && allSteps ? allSteps : [d]));
    }
    if (resetAmplification && representation === 'deformed') {
      ui.comp.value = String(dominantTranslation(values));
    }
    ui.ampl.disabled = ui.animate.disabled = !d;
    setStatus(describe(f));
    if (picked) {
      void showEvolution();
    }
    profilePanel.render();
    render();
  } catch (err) {
    if (ticket === loading) {
      // the lists name what was asked: nothing of the previous choice stays in sight
      current = deform = env = picked = undefined;
      ui.evo.hidden = true;
      profilePanel.render();
      render();
      setStatus(err instanceof Error ? err.message : String(err), true);
    }
  }
}

function describe(f: FieldInfo): string {
  const linear =
    selectedCombination() || ui.envelope.value === 'combinations' ? ' - linear superposition' : '';
  const what = env
    ? ui.envelope.value === 'steps'
      ? 'envelope over all steps'
      : `envelope of ${env.labels.join(', ')}`
    : shownLabel;
  const sub = ui.subLabel.hidden ? '' : `, ${ui.sub.selectedOptions[0]?.textContent ?? ''}`;
  const mean =
    f.support === 'ELGA' && scene?.faces.length ? ' - plates: mean of the Gauss points' : '';
  return `${f.result} ${f.quantity} (${f.support}${sub}) - ${what}${linear}${mean}`;
}

function shownUnit(comp: number): Unit {
  const f = selectedField();
  return unitOf(ui.units.value as UnitSystem, f?.quantity ?? '', f?.components[comp] ?? '');
}

// ---------------------------------------------------------------- drawing

function theme(): Theme {
  const s = getComputedStyle(document.body);
  const v = (name: string, fallback: string) => s.getPropertyValue(name).trim() || fallback;
  return {
    bg: v('--vscode-editor-background', '#1e1e1e'),
    fg: v('--vscode-editor-foreground', '#d4d4d4'),
    muted: v('--vscode-descriptionForeground', '#888888'),
    accent: v('--vscode-focusBorder', '#3794ff'),
    positive: '#3a7fd5',
    negative: '#d5503a',
    font: `${v('--vscode-font-size', '12px')} ${v('--vscode-font-family', 'sans-serif')}`,
  };
}

function sizeCanvas(c: HTMLCanvasElement): [CanvasRenderingContext2D, number, number] {
  const r = c.getBoundingClientRect();
  const dpr = window.devicePixelRatio || 1;
  if (c.width !== Math.round(r.width * dpr) || c.height !== Math.round(r.height * dpr)) {
    c.width = Math.round(r.width * dpr);
    c.height = Math.round(r.height * dpr);
  }
  const ctx = c.getContext('2d')!;
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  return [ctx, r.width, r.height];
}

function state(): DrawState | undefined {
  if (!scene || !cam || !catalog) {
    return undefined;
  }
  const comp = Number(ui.comp.value) || 0;
  const ampl = Number(ui.ampl.value) || 0;
  const base: DrawState = {
    scene,
    mesh: catalog.mesh,
    cam,
    field: env ? env.max : current,
    comp,
    representation,
    deform,
    deformScale: animating ? ampl * Math.sin(phase) : ampl,
    envelope: env,
    diagramPixels: Number(ui.diag.value),
    reference: referenceOf(comp),
    labels: ui.labels.value as LabelMode,
    showUndeformed: true,
    showAxes: ui.axes.checked,
    showNodes: ui.nodes.checked,
    unit: shownUnit(comp),
    chain: profilePanel.open ? profilePanel.chain : undefined,
    highlight: hovered ?? picked,
  };
  if (current && representation !== 'arrows') {
    if (env) {
      const a = valueRange(base, env.min);
      const b = valueRange(base, env.max);
      base.range = [Math.min(a[0], b[0]), Math.max(a[1], b[1])];
    } else {
      base.range = valueRange(base, current);
    }
  }
  return base;
}

let frame = 0;
function render(): void {
  if (frame) {
    return;
  }
  frame = requestAnimationFrame(() => {
    frame = 0;
    const st = state();
    if (!st) {
      return;
    }
    const [ctx, w, h] = sizeCanvas(ui.canvas);
    hits = draw(ctx, w, h, st, theme());
  });
}

function animate(): void {
  if (!animating) {
    return;
  }
  phase += 0.12;
  render();
  requestAnimationFrame(animate);
}

function fit(view?: ViewName): void {
  if (!scene) {
    return;
  }
  const r = ui.canvas.getBoundingClientRect();
  const orientation = view
    ? standardView(view)
    : (cam ?? standardView(preferredView(catalog!.mesh.coords)));
  const pts: Vec3[] = scene.usedNodes.map((n) => scene!.coords[n]);
  framed = true;
  cam = fitCamera(pts, { yaw: orientation.yaw, pitch: orientation.pitch }, r.width, r.height, 0.75);
  render();
}

// ---------------------------------------------------------------- picking and evolution

function pickText(p: Picked): string {
  const st = state();
  if (!st || !current) {
    return '';
  }
  const f = selectedField()!;
  const comp = f.components[st.comp];
  const { factor, label } = shownUnit(st.comp);
  const show = (field: FieldPayload) =>
    `${formatValue(valueAt(st, field, p) * factor)}${label ? ` ${label}` : ''}`;
  const groups = (g: number[]) =>
    g.length ? ` (${g.map((k) => scene!.cellGroups[k]).join(', ')})` : '';
  let head: string;
  if (p.kind === 'node') {
    head = `Node #${p.node + 1}`;
  } else if (p.kind === 'beam') {
    head = `Cell #${p.beam.number}${groups(p.beam.groups)}, x = ${formatValue(p.s * p.beam.axes.length)} / ${formatValue(p.beam.axes.length)}`;
  } else {
    head = `Cell #${p.face.number}${groups(p.face.groups)}, mean`;
  }
  if (env) {
    const values = env.cases.map((c) => valueAt(st, c, p));
    const name = (v: number) => env!.labels[values.indexOf(v)] ?? '';
    const [lo, hi] = [valueAt(st, env.min, p), valueAt(st, env.max, p)];
    const by = (v: number) => (name(v) ? ` (${name(v)})` : '');
    return `${head}\n${comp} min ${show(env.min)}${by(lo)}\n${comp} max ${show(env.max)}${by(hi)}`;
  }
  return `${head}\n${comp} = ${show(current)}`;
}

async function showEvolution(): Promise<void> {
  const f = selectedField();
  const p = picked;
  if (!f || !p || f.steps.length < 2) {
    ui.evo.hidden = true;
    return;
  }
  ui.evo.hidden = false;
  const series = await fetchCases(
    f.steps.map((s) => stepCase(f, s)),
    ui.subLabel.hidden ? '' : ui.sub.value
  );
  const st = state();
  if (!st || p !== picked) {
    return;
  }
  const unit = shownUnit(st.comp);
  const xs = f.steps.map((s) => (timed(f) ? s.time : s.order));
  const ys = series.map((v) => valueAt(st, v, p) * unit.factor);
  const [ctx, w, h] = sizeCanvas(ui.series);
  const title = `${pickText(p).split('\n')[0]}: ${withUnit(f.components[st.comp], unit)} over the steps (${
    timed(f) ? 'time / position / frequency' : 'order'
  })`;
  drawSeries(ctx, w, h, xs, ys, selectedCombination() ? -1 : Number(ui.step.value), title, theme());
  render();
}

// ---------------------------------------------------------------- mouse

let drag: { x: number; y: number; button: number; shift: boolean } | undefined;
ui.canvas.addEventListener('mousedown', (e) => {
  drag = { x: e.clientX, y: e.clientY, button: e.button, shift: e.shiftKey };
  ui.canvas.style.cursor = 'grabbing';
});
window.addEventListener('mouseup', (e) => {
  if (
    drag &&
    Math.hypot(e.clientX - drag.x, e.clientY - drag.y) < 3 &&
    hits &&
    e.target === ui.canvas
  ) {
    const r = ui.canvas.getBoundingClientRect();
    const at = (nodes: boolean) => pick(hits!, e.clientX - r.left, e.clientY - r.top, nodes);
    if (profilePanel.picking) {
      profilePanel.pick(at(profilePanel.picking === 'nodes'));
    } else {
      picked = at(current?.support === 'NODE');
      void showEvolution();
      render();
    }
  }
  drag = undefined;
  ui.canvas.style.cursor = 'grab';
});
ui.canvas.addEventListener('mousemove', (e) => {
  const r = ui.canvas.getBoundingClientRect();
  if (drag && cam) {
    const dx = e.clientX - drag.x;
    const dy = e.clientY - drag.y;
    drag.x = e.clientX;
    drag.y = e.clientY;
    if (drag.button === 0 && !drag.shift) {
      cam.yaw -= dx * 0.008;
      cam.pitch = Math.max(-Math.PI / 2, Math.min(Math.PI / 2, cam.pitch + dy * 0.008));
    } else {
      const s = cam && basis(cam);
      if (s) {
        const k = 1 / cam.zoom;
        framed = false;
        cam.target = [0, 1, 2].map(
          (i) => cam!.target[i] - dx * k * s.right[i] + dy * k * s.up[i]
        ) as Vec3;
      }
    }
    render();
    return;
  }
  if (!hits) {
    return;
  }
  const nodes = profilePanel.picking
    ? profilePanel.picking === 'nodes'
    : current?.support === 'NODE';
  hovered = pick(hits, e.clientX - r.left, e.clientY - r.top, nodes);
  if (hovered) {
    ui.tip.hidden = false;
    ui.tip.textContent = pickText(hovered);
    ui.tip.style.left = `${Math.min(e.clientX - r.left + 14, r.width - ui.tip.offsetWidth - 4)}px`;
    ui.tip.style.top = `${e.clientY - r.top + 14}px`;
  } else {
    ui.tip.hidden = true;
  }
  render();
});
ui.canvas.addEventListener('mouseleave', () => {
  hovered = undefined;
  ui.tip.hidden = true;
  render();
});
ui.canvas.addEventListener('contextmenu', (e) => e.preventDefault());
ui.canvas.addEventListener('dblclick', () => fit());
ui.canvas.addEventListener(
  'wheel',
  (e) => {
    e.preventDefault();
    if (!cam) {
      return;
    }
    const r = ui.canvas.getBoundingClientRect();
    const s = basis(cam);
    const f = Math.exp(-e.deltaY * 0.0015);
    // keep the model point under the mouse in place
    const ox = (e.clientX - r.left - r.width / 2) / cam.zoom;
    const oy = -(e.clientY - r.top - r.height / 2) / cam.zoom;
    const shift = 1 - 1 / f;
    cam.target = [0, 1, 2].map(
      (i) => cam!.target[i] + shift * (ox * s.right[i] + oy * s.up[i])
    ) as Vec3;
    cam.zoom *= f;
    framed = false;
    render();
  },
  { passive: false }
);

// ---------------------------------------------------------------- controls

ui.result.addEventListener('change', fillFields);
ui.field.addEventListener('change', fillField);
ui.comp.addEventListener('change', () => {
  profilePanel.render();
  render();
  if (picked) {
    void showEvolution();
  }
});
ui.step.addEventListener('change', () => {
  if (!selectedCombination()) {
    ui.stepRange.value = ui.step.value;
  }
  void loadStep();
});
ui.stepRange.addEventListener('input', () => {
  ui.step.value = ui.stepRange.value;
  void loadStep();
});
ui.sub.addEventListener('change', () => void loadStep(true));
ui.envelope.addEventListener('change', () => void loadStep());
ui.units.addEventListener('change', () => {
  profilePanel.render();
  if (picked) {
    void showEvolution();
  }
  render();
});
ui.deformed.addEventListener('change', () => void loadStep(true));
ui.animate.addEventListener('change', () => {
  animating = ui.animate.checked;
  phase = Math.PI / 2;
  if (animating) {
    animate();
  } else {
    render();
  }
});
for (const el of [ui.ampl, ui.labels, ui.diag, ui.axes, ui.nodes]) {
  el.addEventListener('input', render);
  el.addEventListener('change', render);
}
ui.fit.addEventListener('click', () => fit());
document
  .querySelectorAll<HTMLButtonElement>('button[data-view]')
  .forEach((b) => b.addEventListener('click', () => fit(b.dataset.view as ViewName)));
ui.closeEvo.addEventListener('click', () => {
  picked = undefined;
  ui.evo.hidden = true;
  render();
});
new ResizeObserver(() => {
  if (cam && framed && ui.canvas.clientWidth > 0) {
    fit(); // a panel was opened or closed: keep the whole structure in sight
  } else {
    render();
  }
}).observe(ui.canvas);

// ---------------------------------------------------------------- combinations and profile

const combos = new CombinationsPanel({
  fields: () => catalog?.fields ?? [],
  current: () => {
    const f = selectedField();
    return f && { result: f.result, order: shownStep(f).order };
  },
  changed: () => {
    storeCombinations(combos.list);
    const f = selectedField();
    if (f) {
      fillSteps(f, true);
      if (!ui.step.value) {
        ui.step.value = ui.stepRange.value;
      }
      void loadStep();
    }
  },
});

const profilePanel = new ProfilePanel({
  shown,
  theme: plotTheme,
  redraw: () => {
    hovered = undefined;
    render();
  },
  hover: (at) => {
    hovered = at;
    render();
  },
  exportScale: () => Number(ui.exportScale.value),
  save,
  copy,
});

function plotTheme(): PlotTheme {
  const t = theme();
  const font = getComputedStyle(document.body).getPropertyValue('--vscode-font-family').trim();
  return {
    bg: t.bg,
    fg: t.fg,
    muted: t.muted,
    grid: 'rgba(128,128,128,0.25)',
    line: t.accent,
    positive: t.positive,
    negative: t.negative,
    fontFamily: font || 'sans-serif',
  };
}

function shown(): Shown | undefined {
  const f = selectedField();
  if (!scene || !catalog || !f) {
    return undefined;
  }
  const comp = Number(ui.comp.value) || 0;
  const cases = env ? env.cases : current ? [current] : [];
  return {
    scene,
    mesh: catalog.mesh,
    comp,
    component: f.components[comp],
    unit: shownUnit(comp),
    lengthUnit: lengthUnit(ui.units.value as UnitSystem),
    // the field was changed and its values are not read yet
    cases: cases.every((c) => c.components.join() === f.components.join()) ? cases : [],
    labels: env ? env.labels : [shownLabel],
    labelsFr: env ? env.labelsFr : [inFrench(shownLabel)],
    title: `${f.result} ${f.quantity}, ${f.components[comp]}`,
    fileName: exportName(f, comp),
    overSubPoints: !ui.subLabel.hidden && ['max', 'min'].includes(ui.sub.value),
  };
}

const toggles: [HTMLButtonElement, HTMLElement][] = [
  [ui.showCombos, ui.combos],
  [ui.showExport, ui.export],
];
for (const [button, panel] of toggles) {
  button.addEventListener('click', () => {
    panel.hidden = !panel.hidden;
    button.classList.toggle('on', !panel.hidden);
  });
}
$('showProfile').addEventListener('click', () => profilePanel.show(!profilePanel.open));

// ---------------------------------------------------------------- exports

const PAPER_THEME: Theme = {
  bg: '#ffffff',
  fg: '#1f2328',
  muted: '#59636e',
  accent: '#1f4e8c',
  positive: '#3a7fd5',
  negative: '#d5503a',
  font: '12px "Segoe UI", Helvetica, Arial, sans-serif',
};

function exportName(f: FieldInfo, comp: number): string {
  const file = catalog!.file
    .split(/[\\/]/)
    .pop()!
    .replace(/\.[^.]*$/, '');
  return [file, f.result, f.quantity, f.components[comp], env ? 'envelope' : shownLabel]
    .join('_')
    .replace(/[^\w.+-]+/g, '_');
}

/** The view as a PNG data URI, `scale` pixels per screen pixel, its description below. */
function viewPng(scale: number, paper: boolean, caption: string): string | undefined {
  const st = state();
  if (!st) {
    return undefined;
  }
  const r = ui.canvas.getBoundingClientRect();
  const canvas = document.createElement('canvas');
  canvas.width = Math.round(r.width * scale);
  canvas.height = Math.round(r.height * scale);
  const ctx = canvas.getContext('2d')!;
  ctx.scale(scale, scale);
  const t = paper ? PAPER_THEME : theme();
  draw(ctx, r.width, r.height, { ...st, highlight: undefined }, t);
  ctx.textAlign = 'left';
  ctx.fillStyle = t.fg;
  ctx.fillText(caption, 8, r.height - 12);
  return canvas.toDataURL('image/png');
}

$('exportPng').addEventListener('click', () => {
  const f = selectedField();
  const png = viewPng(
    Number(ui.exportScale.value),
    ui.exportPaper.checked,
    ui.status.textContent ?? ''
  );
  if (f && png) {
    save(`${exportName(f, Number(ui.comp.value))}.png`, { base64: png.split(',')[1] });
  }
});

$('exportReport').addEventListener('click', () => {
  const f = selectedField();
  const now = shown();
  if (!f || !now?.cases.length || !scene || !catalog) {
    return;
  }
  const rows = f.components.flatMap((component, k): ReportRow[] => {
    const e = extremes(scene!, catalog!.mesh, now.cases, k);
    return e ? [{ component, unit: shownUnit(k), ...e }] : [];
  });
  const single = selectedCombination();
  const over = env ? ui.envelope.value === 'combinations' : Boolean(single);
  const plot = profilePanel.paperSvg('fr');
  const choice = ui.subLabel.hidden
    ? undefined
    : subPointChoices(f).find(([v]) => v === ui.sub.value)?.[2];
  const html = reportHtml({
    file: catalog.file,
    mesh: catalog.mesh.name,
    date: new Date(),
    result: f.result,
    quantity: f.quantity,
    support: f.support,
    component: withUnit(now.component, now.unit),
    cases: now.labelsFr,
    envelope: Boolean(env),
    subPoint: choice,
    units:
      ui.units.value === 'none'
        ? "celles de l'étude (le fichier MED ne les précise pas)"
        : `étude en ${{ 'N-m': 'N, m', kN: 'N, m', 'MN-m': 'MN, m', 'N-mm': 'N, mm' }[ui.units.value]}, déclarées par l'utilisateur`,
    amplification: deform ? Number(ui.ampl.value) : undefined,
    view: viewPng(Number(ui.exportScale.value), true, '')!,
    profile: plot && {
      svg: plot.svg,
      caption: `Diagramme déplié de ${now.component} le long de ${profilePanel.chain!.links.length} barres.`,
    },
    rows,
    lengthUnit: now.lengthUnit,
    cellGroups: scene.cellGroups,
    combinations: over ? (env ? combos.list : [single!]) : [],
  });
  save(`${exportName(f, now.comp)}.html`, { text: html });
});

// ---------------------------------------------------------------- start

async function init(c: CatalogPayload, stored: unknown): Promise<void> {
  catalog = c;
  clearCache();
  picked = hovered = undefined;
  const axesField = c.fields.find((f) => f.name === 'RepLocal_Y');
  let localY = new Map<number, Vec3>();
  if (axesField) {
    const [y] = await fetchCases([stepCase(axesField, axesField.steps[0])], '');
    localY = localYOf(y, c.mesh);
  }
  scene = buildScene(c.mesh, localY);
  current = deform = env = undefined;
  combos.list = parseCombinations(stored);
  combos.render();
  profilePanel.reset(scene);
  const results = [...new Set(c.fields.map((f) => f.result))].filter((r) => r !== 'RepLocal');
  options(
    ui.result,
    results.map((r) => [r, r])
  );
  cam = undefined;
  fit(preferredView(c.mesh.coords));
  if (results.length) {
    fillFields();
  } else {
    setStatus('No result field in this file: the structure alone is shown.');
    render();
  }
}

connect({
  catalog: (c, stored) => void init(c, stored),
  error: (message) => setStatus(message, true),
});
