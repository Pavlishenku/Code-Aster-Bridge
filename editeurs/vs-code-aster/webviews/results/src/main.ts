/**
 * Results viewer of bar and plate structures: the webview side. The extension host reads
 * the MED file (src/ResultsViewer.ts) and answers the requests posted here.
 */
import './style.css';
import type { CatalogPayload, FieldInfo, FieldPayload } from '../../../src/med/resultsTypes';
import { formatValue } from './core/colors';
import { buildScene, envelope, localYOf, nodeMotion } from './core/model';
import type { Scene } from './core/model';
import { fitCamera, preferredView, standardView } from './core/view';
import type { Camera, ViewName } from './core/view';
import { draw, drawSeries, maxAbs, pick, valueAt, valueRange } from './render';
import type { DrawState, HitIndex, LabelMode, Picked, Representation, Theme } from './render';
import type { Vec3 } from './core/vec';

interface VsCodeApi {
  postMessage(message: unknown): void;
}
declare function acquireVsCodeApi(): VsCodeApi;
const vscode = acquireVsCodeApi();

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const ui = {
  result: $<HTMLSelectElement>('result'),
  field: $<HTMLSelectElement>('field'),
  comp: $<HTMLSelectElement>('comp'),
  step: $<HTMLSelectElement>('step'),
  stepRange: $<HTMLInputElement>('stepRange'),
  envelope: $<HTMLInputElement>('envelope'),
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
};

let catalog: CatalogPayload | undefined;
let scene: Scene | undefined;
let cam: Camera | undefined;
let hits: HitIndex | undefined;
let current: FieldPayload | undefined;
let deform: FieldPayload | undefined;
let env: { min: FieldPayload; max: FieldPayload } | undefined;
let representation: Representation = 'colors';
let picked: Picked | undefined;
let hovered: Picked | undefined;
let phase = 0;
let animating = false;

// ---------------------------------------------------------------- requests to the host

const cache = new Map<string, FieldPayload>();
const waiting = new Map<
  number,
  { resolve: (v: FieldPayload[]) => void; reject: (e: Error) => void }
>();
let nextId = 1;

async function fetchSteps(field: string, steps: string[]): Promise<FieldPayload[]> {
  const missing = steps.filter((s) => !cache.has(`${field}|${s}`));
  if (missing.length) {
    const id = nextId++;
    const data = await new Promise<FieldPayload[]>((resolve, reject) => {
      waiting.set(id, { resolve, reject });
      vscode.postMessage({ type: 'series', id, field, steps: missing });
    });
    data.forEach((d) => cache.set(`${field}|${d.stepKey}`, d));
  }
  return steps.map((s) => cache.get(`${field}|${s}`)!);
}

window.addEventListener('message', (event: MessageEvent) => {
  const msg = event.data;
  if (msg.type === 'catalog') {
    init(msg.catalog as CatalogPayload);
  } else if (msg.type === 'series') {
    const w = waiting.get(msg.id);
    waiting.delete(msg.id);
    w?.resolve(msg.data as FieldPayload[]);
  } else if (msg.type === 'error') {
    const w = msg.id !== undefined ? waiting.get(msg.id) : undefined;
    if (w) {
      waiting.delete(msg.id);
      w.reject(new Error(msg.message));
    }
    setStatus(msg.message, true);
  }
});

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
  const timeLabel = f.steps.some((s) => s.time !== 0) ? 't = ' : '';
  options(
    ui.step,
    f.steps.map((s, i) => [
      String(i),
      `${s.order}${timeLabel ? `  (${timeLabel}${formatValue(s.time)})` : ''}`,
    ]),
    false
  );
  ui.stepRange.max = String(f.steps.length - 1);
  ui.stepRange.value = ui.step.value = '0';
  ui.stepRange.disabled = f.steps.length < 2;
  ui.envelope.disabled = f.steps.length < 2 || representation === 'deformed';
  if (ui.envelope.disabled) {
    ui.envelope.checked = false;
  }
  ui.deformed.checked = representation === 'deformed';
  picked = undefined;
  ui.evo.hidden = true;
  void loadStep(true);
}

/** Displacement field of the same result at the same order number, for the deformed shape. */
function displacementFor(
  f: FieldInfo,
  order: number
): { field: FieldInfo; key: string } | undefined {
  if (DISPLACEMENTS.has(f.quantity) && f.support === 'NODE') {
    const s = f.steps.find((x) => x.order === order);
    return s ? { field: f, key: s.key } : undefined;
  }
  const d = fieldsOf(f.result).find((x) => x.quantity === 'DEPL');
  const s = d?.steps.find((x) => x.order === order);
  return d && s ? { field: d, key: s.key } : undefined;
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

let loading = 0;
async function loadStep(resetAmplification = false): Promise<void> {
  const f = selectedField();
  if (!f || !scene) {
    return;
  }
  const ticket = ++loading;
  const step = f.steps[Number(ui.step.value)];
  try {
    setStatus('Reading...');
    if (resetAmplification) {
      allSteps =
        f.steps.length <= WHOLE
          ? await fetchSteps(
              f.name,
              f.steps.map((s) => s.key)
            )
          : undefined;
    }
    const [values] = await fetchSteps(f.name, [step.key]);
    let d: FieldPayload | undefined;
    let dAll: FieldPayload[] = [];
    if (ui.deformed.checked) {
      const src = displacementFor(f, step.order);
      d = src ? (await fetchSteps(src.field.name, [src.key]))[0] : undefined;
      dAll = src && src.field.name === f.name && allSteps ? allSteps : d ? [d] : [];
    }
    let e: typeof env;
    if (ui.envelope.checked) {
      e = envelope(
        await fetchSteps(
          f.name,
          f.steps.map((s) => s.key)
        )
      );
    }
    if (ticket !== loading) {
      return;
    }
    current = values;
    deform = d;
    env = e;
    if (d && (resetAmplification || !Number(ui.ampl.value))) {
      ui.ampl.value = String(autoAmplification(dAll));
    }
    if (resetAmplification && representation === 'deformed') {
      ui.comp.value = String(dominantTranslation(values));
    }
    ui.ampl.disabled = ui.animate.disabled = !d;
    setStatus(describe(f, step.order, step.time));
    if (picked) {
      void showEvolution();
    }
    render();
  } catch (err) {
    setStatus(err instanceof Error ? err.message : String(err), true);
  }
}

function describe(f: FieldInfo, order: number, time: number): string {
  const what = env
    ? 'envelope over all steps'
    : `order ${order}${time !== 0 ? `, t = ${formatValue(time)}` : ''}`;
  return `${f.result} ${f.quantity} (${f.support}) - ${what}`;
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
    return `${head}\n${comp} min ${formatValue(valueAt(st, env.min, p))}, max ${formatValue(valueAt(st, env.max, p))}`;
  }
  return `${head}\n${comp} = ${formatValue(valueAt(st, current, p))}`;
}

async function showEvolution(): Promise<void> {
  const f = selectedField();
  const p = picked;
  if (!f || !p || f.steps.length < 2) {
    ui.evo.hidden = true;
    return;
  }
  ui.evo.hidden = false;
  const series = await fetchSteps(
    f.name,
    f.steps.map((s) => s.key)
  );
  const st = state();
  if (!st || p !== picked) {
    return;
  }
  const xs = f.steps.map((s) => (f.steps.some((x) => x.time !== 0) ? s.time : s.order));
  const ys = series.map((v) => valueAt(st, v, p));
  const [ctx, w, h] = sizeCanvas(ui.series);
  const title = `${pickText(p).split('\n')[0]}: ${f.components[st.comp]} over the steps (${
    f.steps.some((x) => x.time !== 0) ? 'time / position / frequency' : 'order'
  })`;
  drawSeries(ctx, w, h, xs, ys, Number(ui.step.value), title, theme());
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
    picked = pick(hits, e.clientX - r.left, e.clientY - r.top, current?.support === 'NODE');
    void showEvolution();
    render();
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
      const s = st0();
      if (s) {
        const k = 1 / cam.zoom;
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
  hovered = pick(hits, e.clientX - r.left, e.clientY - r.top, current?.support === 'NODE');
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
    const s = st0()!;
    const f = Math.exp(-e.deltaY * 0.0015);
    // keep the model point under the mouse in place
    const ox = (e.clientX - r.left - r.width / 2) / cam.zoom;
    const oy = -(e.clientY - r.top - r.height / 2) / cam.zoom;
    const shift = 1 - 1 / f;
    cam.target = [0, 1, 2].map(
      (i) => cam!.target[i] + shift * (ox * s.right[i] + oy * s.up[i])
    ) as Vec3;
    cam.zoom *= f;
    render();
  },
  { passive: false }
);

function st0() {
  if (!cam) {
    return undefined;
  }
  const cy = Math.cos(cam.yaw);
  const sy = Math.sin(cam.yaw);
  const cp = Math.cos(cam.pitch);
  const sp = Math.sin(cam.pitch);
  return { right: [cy, sy, 0] as Vec3, up: [-sp * sy, sp * cy, cp] as Vec3 };
}

// ---------------------------------------------------------------- controls

ui.result.addEventListener('change', fillFields);
ui.field.addEventListener('change', fillField);
ui.comp.addEventListener('change', () => {
  render();
  if (picked) {
    void showEvolution();
  }
});
ui.step.addEventListener('change', () => {
  ui.stepRange.value = ui.step.value;
  void loadStep();
});
ui.stepRange.addEventListener('input', () => {
  ui.step.value = ui.stepRange.value;
  void loadStep();
});
ui.envelope.addEventListener('change', () => void loadStep());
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
new ResizeObserver(() => render()).observe(ui.canvas);

// ---------------------------------------------------------------- start

async function init(c: CatalogPayload): Promise<void> {
  catalog = c;
  cache.clear();
  const axesField = c.fields.find((f) => f.name === 'RepLocal_Y');
  let localY = new Map<number, Vec3>();
  if (axesField) {
    const [y] = await fetchSteps(axesField.name, [axesField.steps[0].key]);
    localY = localYOf(y, c.mesh);
  }
  scene = buildScene(c.mesh, localY);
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

vscode.postMessage({ type: 'ready' });
