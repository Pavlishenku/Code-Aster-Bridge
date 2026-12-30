/**
 * Unfolded diagram along a chain of bars: choice of the chain (a group, or nodes or bars
 * picked in the view), plot, read-out under the mouse, exports.
 */
import type { FieldPayload, MeshPayload } from '../../../src/med/resultsTypes';
import { chainFromBeams, chainThroughNodes, reverseChain } from './core/chain';
import type { Chain } from './core/chain';
import { formatValue } from './core/colors';
import type { Beam, Scene } from './core/model';
import {
  envelopeProfile,
  flipsSign,
  profile,
  profileCsv,
  readAt,
  upwardAxis,
} from './core/profile';
import type { EnvelopeProfile, ProfilePiece } from './core/profile';
import { PAPER, renderProfile } from './core/profileSvg';
import type { Plot, PlotTheme } from './core/profileSvg';
import { withUnit } from './core/units';
import type { Unit } from './core/units';
import type { Picked } from './render';

/** What the window shows, for the chain to draw it. */
export interface Shown {
  scene: Scene;
  mesh: MeshPayload;
  comp: number;
  component: string;
  unit: Unit;
  lengthUnit: string;
  /** one case, or those of the envelope */
  cases: FieldPayload[];
  labels: string[];
  /** the same names in French, for the report */
  labelsFr: string[];
  /** e.g. "RESU EFGE_ELNO, order 2" */
  title: string;
  /** name of the exported files, without extension */
  fileName: string;
  /** the values are a maximum or a minimum over sub-points */
  overSubPoints: boolean;
}

interface Context {
  shown(): Shown | undefined;
  theme(): PlotTheme;
  /** redraw the 3D view (chain changed) */
  redraw(): void;
  hover(at: Picked | undefined): void;
  exportScale(): number;
  save(name: string, content: { text: string } | { base64: string }): void;
  copy(text: string): void;
}

/** Texts of the plot: English in the window and the files, French in the report. */
const TEXTS = {
  en: {
    up: 'up: local +',
    tension: ', drawn on the tension side',
    envelope: (n: number, a: string, b: string) => `envelope of ${n} cases (${a} to ${b})`,
    abscissa: 'abscissa along the chain',
    node: 'node',
  },
  fr: {
    up: 'vers le haut : +',
    tension: ' local, côté de la fibre tendue',
    envelope: (n: number, a: string, b: string) => `enveloppe de ${n} cas (${a} à ${b})`,
    abscissa: 'abscisse le long de la file de barres',
    node: 'noeud',
  },
};

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;

export class ProfilePanel {
  public chain: Chain | undefined;
  private nodes: number[] = [];
  private bars: Beam[] = [];
  private reversed = false;
  private plot: Plot | undefined;
  private pieces: ProfilePiece[][] = [];
  private envelope: EnvelopeProfile | undefined;
  private readonly box = $('profile');
  private readonly source = $<HTMLSelectElement>('chainSource');
  private readonly area = $('plot');
  private readonly tip = $('plotTip');
  private readonly hint = $('chainHint');
  private readonly comma = $<HTMLInputElement>('decimalComma');

  constructor(private readonly ctx: Context) {
    this.source.addEventListener('change', () => this.clear());
    $('chainReverse').addEventListener('click', () => {
      this.reversed = !this.reversed;
      this.rebuild();
    });
    $('chainClear').addEventListener('click', () => this.clear());
    $('closeProfile').addEventListener('click', () => this.show(false));
    $('profileCopy').addEventListener('click', () => {
      const text = this.table('\t');
      if (text) {
        this.ctx.copy(text);
      }
    });
    $('profileCsv').addEventListener('click', () => {
      const text = this.table(';');
      if (text) {
        this.ctx.save(`${this.fileName()}.csv`, { text });
      }
    });
    $('profileSvg').addEventListener('click', () => {
      const text = this.paperSvg();
      if (text) {
        this.ctx.save(`${this.fileName()}.svg`, { text: text.svg });
      }
    });
    $('profilePng').addEventListener('click', () => void this.savePng());
    this.area.addEventListener('mousemove', (e) => this.readOut(e));
    this.area.addEventListener('mouseleave', () => {
      this.tip.hidden = true;
      $('plot').querySelector('.cursor')?.remove();
      this.ctx.hover(undefined);
    });
    new ResizeObserver(() => this.render()).observe(this.area);
  }

  public get open(): boolean {
    return !this.box.hidden;
  }

  public show(open: boolean): void {
    this.box.hidden = !open;
    $('showProfile').classList.toggle('on', open);
    this.render();
    this.ctx.redraw();
  }

  /** New mesh: the groups that hold bars, and no chain. */
  public reset(scene: Scene): void {
    const groups = [...new Set(scene.beams.flatMap((b) => b.groups))].sort((a, b) =>
      scene.cellGroups[a].localeCompare(scene.cellGroups[b])
    );
    const option = (value: string, text: string) => new Option(text, value);
    this.source.replaceChildren(
      option('nodes', 'pick nodes'),
      option('bars', 'pick bars'),
      ...groups.map((g) => option(`group:${g}`, `group ${scene.cellGroups[g]}`))
    );
    this.clear();
  }

  private clear(): void {
    this.nodes = [];
    this.bars = [];
    this.reversed = false;
    this.rebuild();
  }

  /** What a click in the view picks for the chain: undefined when it is not for us. */
  public get picking(): 'nodes' | 'bars' | undefined {
    const v = this.source.value;
    return this.open && (v === 'nodes' || v === 'bars') ? v : undefined;
  }

  public pick(at: Picked | undefined): void {
    if (at?.kind === 'node') {
      if (this.nodes[this.nodes.length - 1] === at.node) {
        this.nodes.pop();
      } else {
        this.nodes.push(at.node);
      }
    } else if (at?.kind === 'beam' && this.picking === 'nodes') {
      this.pick({ kind: 'node', node: at.s < 0.5 ? at.beam.n1 : at.beam.n2 });
      return;
    } else if (at?.kind === 'beam') {
      const k = this.bars.indexOf(at.beam);
      if (k < 0) {
        this.bars.push(at.beam);
      } else {
        this.bars.splice(k, 1);
      }
    } else {
      return;
    }
    this.rebuild();
  }

  private rebuild(): void {
    const scene = this.ctx.shown()?.scene;
    this.chain = undefined;
    const source = this.source.value;
    try {
      if (!scene) {
        return;
      }
      if (source === 'nodes') {
        if (this.nodes.length < 2) {
          const start = this.nodes.length ? `from node #${this.nodes[0] + 1}: ` : '';
          this.say(`${start}click the ${start ? 'end' : 'start'} node in the view`);
        } else {
          this.chain = chainThroughNodes(scene, this.nodes);
        }
      } else if (source === 'bars') {
        if (this.bars.length) {
          this.chain = chainFromBeams(scene, this.bars);
        } else {
          this.say('click the bars in the view, again to remove one');
        }
      } else {
        const g = Number(source.slice('group:'.length));
        this.chain = chainFromBeams(
          scene,
          scene.beams.filter((b) => b.groups.includes(g))
        );
      }
      if (this.chain && this.reversed) {
        this.chain = reverseChain(this.chain);
      }
    } catch (err) {
      this.say(err instanceof Error ? err.message : String(err), true);
    }
    this.render();
    this.ctx.redraw();
  }

  private say(text: string, error = false): void {
    this.hint.textContent = text;
    this.hint.classList.toggle('error', error);
  }

  /** Draws the diagram again: the case, the component or the size changed. */
  public render(): void {
    this.pieces = [];
    this.envelope = undefined;
    this.plot = undefined;
    const shown = this.open ? this.ctx.shown() : undefined;
    if (shown && this.chain) {
      try {
        this.compute(shown, this.chain);
      } catch (err) {
        this.say(err instanceof Error ? err.message : String(err), true);
      }
    }
    const r = this.area.getBoundingClientRect();
    if (shown && this.chain && this.pieces.length && r.width > 100 && r.height > 90) {
      this.plot = this.draw(shown, this.chain, [r.width, r.height], this.ctx.theme());
    }
    this.area.innerHTML = this.plot?.svg ?? '';
    for (const id of ['profileCopy', 'profileCsv', 'profileSvg', 'profilePng', 'chainReverse']) {
      $<HTMLButtonElement>(id).disabled = id === 'chainReverse' ? !this.chain : !this.pieces.length;
    }
  }

  private compute(shown: Shown, chain: Chain): void {
    const { cases, mesh, comp, component } = shown;
    if (!cases.length) {
      return;
    }
    if (shown.overSubPoints && flipsSign(chain, cases[0], comp)) {
      this.say(
        `${component} changes sign on the bars met against their mesh: ` +
          'choose one sub-point instead of a maximum or minimum',
        true
      );
      return;
    }
    const all = cases.map((f) => profile(chain, f, mesh, comp));
    if (!all[0].length) {
      this.say('no value of this field on the chain', true);
      return;
    }
    if (cases.length > 1) {
      this.envelope = envelopeProfile(all);
      this.pieces = [this.envelope.max, this.envelope.min];
    } else {
      this.pieces = [all[0]];
    }
    const against = chain.links.filter((k) => k.reversed).length;
    const length = `${formatValue(chain.length)}${shown.lengthUnit ? ` ${shown.lengthUnit}` : ''}`;
    this.say(
      `${chain.links.length} bars, length ${length}` +
        (against ? `, ${against} met against their mesh (signs of the chain direction)` : '')
    );
  }

  private draw(
    shown: Shown,
    chain: Chain,
    size: [number, number],
    theme: PlotTheme,
    lang: 'en' | 'fr' = 'en'
  ): Plot {
    const words = TEXTS[lang];
    const labels = lang === 'fr' ? shown.labelsFr : shown.labels;
    const axis = upwardAxis(shown.component);
    const moment = /^(MF[YZ]|K[YZ])$/.test(shown.component);
    const side = axis ? `${words.up}${axis}${moment ? words.tension : ''}` : '';
    const last = labels.length - 1;
    const cases = last ? words.envelope(last + 1, labels[0], labels[last]) : labels[0];
    return renderProfile({
      width: Math.round(size[0]),
      height: Math.round(size[1]),
      title: shown.title,
      subtitle: [cases, side].filter(Boolean).join('; '),
      component: shown.component,
      series: this.pieces,
      chain,
      factor: shown.unit.factor,
      yLabel: withUnit(shown.component, shown.unit),
      xLabel: `${words.abscissa}${shown.lengthUnit ? ` (${shown.lengthUnit})` : ''}`,
      nodeLabel: words.node,
      decimalComma: lang === 'fr',
      theme,
    });
  }

  // -------------------------------------------------------------- read-out

  private readOut(e: MouseEvent): void {
    const shown = this.ctx.shown();
    const { plot, chain } = this;
    if (!plot || !chain || !shown) {
      return;
    }
    const r = this.area.getBoundingClientRect();
    const perPixel = chain.length / (plot.right - plot.left);
    const x = (e.clientX - r.left - plot.left) * perPixel;
    this.area.querySelector('.cursor')?.remove();
    if (x < -8 * perPixel || x > chain.length + 8 * perPixel) {
      this.tip.hidden = true;
      this.ctx.hover(undefined);
      return;
    }
    const at = Math.min(chain.length, Math.max(0, x));
    const reads = this.pieces.map((p) => readAt(p, at, 6 * perPixel));
    if (!reads[0].length) {
      this.tip.hidden = true;
      return;
    }
    const f = shown.unit.factor;
    const unit = shown.unit.label ? ` ${shown.unit.label}` : '';
    const lines = [`x = ${formatValue(reads[0][0].x)} ${shown.lengthUnit}`.trimEnd()];
    reads[0].forEach((q, i) => {
      const cell = `cell #${q.link.beam.number}${q.link.reversed ? ' (reversed)' : ''}`;
      if (this.envelope) {
        const low = reads[1][i];
        lines.push(
          `${cell}: max ${formatValue(q.value * f)}${unit} (${this.caseAt(shown, q.link, q.x, 'maxCase')})`,
          `${' '.repeat(cell.length)}  min ${formatValue(low.value * f)}${unit} (${this.caseAt(shown, q.link, q.x, 'minCase')})`
        );
      } else {
        lines.push(`${cell}: ${shown.component} = ${formatValue(q.value * f)}${unit}`);
      }
    });
    this.tip.hidden = false;
    this.tip.textContent = lines.join('\n');
    const px = plot.left + reads[0][0].x / perPixel;
    this.tip.style.left = `${px + 12 + this.tip.offsetWidth > r.width ? px - 12 - this.tip.offsetWidth : px + 12}px`;
    this.tip.style.top = `${this.area.offsetTop + Math.min(plot.top + 6, r.height - this.tip.offsetHeight)}px`;
    const { fg, bg } = this.ctx.theme();
    const dots = reads
      .flat()
      .map(
        (q) =>
          `<circle cx="${px}" cy="${plot.toY(q.value * f)}" r="4" fill="${fg}" stroke="${bg}" stroke-width="2"/>`
      );
    this.area.insertAdjacentHTML(
      'beforeend',
      `<svg class="cursor" width="${r.width}" height="${r.height}"><line x1="${px}" x2="${px}" y1="${plot.top}" y2="${plot.bottom}" stroke="${fg}" stroke-opacity="0.5"/>${dots.join('')}</svg>`
    );
    const q = reads[0][0];
    this.ctx.hover({ kind: 'beam', beam: q.link.beam, s: q.s });
  }

  /** Case that gives the extreme at the point nearest to an abscissa. */
  private caseAt(
    shown: Shown,
    link: ProfilePiece['link'],
    x: number,
    which: 'minCase' | 'maxCase'
  ): string {
    const env = this.envelope!;
    const i = env.max.findIndex((p) => p.link === link);
    const pts = env.max[i].points;
    const near = pts.reduce((a, p, j) => (Math.abs(p.x - x) < Math.abs(pts[a].x - x) ? j : a), 0);
    return shown.labels[env[which][i][near]];
  }

  // -------------------------------------------------------------- exports

  private fileName(): string {
    return `${this.ctx.shown()?.fileName ?? 'profile'}_profile`;
  }

  private table(separator: string): string | undefined {
    const shown = this.ctx.shown();
    if (!shown || !this.chain || !this.pieces.length) {
      return undefined;
    }
    const name = withUnit(shown.component, shown.unit);
    const env = this.envelope;
    const note = (which: number[][]) => ({
      title: 'case',
      at: (i: number, j: number) => shown.labels[which[i][j]],
    });
    return profileCsv(
      env
        ? [
            { title: `max ${name}`, pieces: env.max, note: note(env.maxCase) },
            { title: `min ${name}`, pieces: env.min, note: note(env.minCase) },
          ]
        : [{ title: name, pieces: this.pieces[0] }],
      {
        separator,
        decimalComma: this.comma.checked,
        lengthUnit: shown.lengthUnit,
        factor: shown.unit.factor,
      }
    );
  }

  /** The diagram on white, for a file or the report. */
  public paperSvg(lang: 'en' | 'fr' = 'en'): Plot | undefined {
    const shown = this.open ? this.ctx.shown() : undefined;
    return shown && this.chain && this.pieces.length
      ? this.draw(shown, this.chain, [1000, 380], PAPER, lang)
      : undefined;
  }

  private async savePng(): Promise<void> {
    const plot = this.paperSvg();
    if (!plot) {
      return;
    }
    const scale = this.ctx.exportScale();
    const image = new Image();
    image.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(plot.svg)}`;
    await image.decode();
    const canvas = document.createElement('canvas');
    canvas.width = image.width * scale;
    canvas.height = image.height * scale;
    canvas.getContext('2d')!.drawImage(image, 0, 0, canvas.width, canvas.height);
    this.ctx.save(`${this.fileName()}.png`, {
      base64: canvas.toDataURL('image/png').split(',')[1],
    });
  }
}
