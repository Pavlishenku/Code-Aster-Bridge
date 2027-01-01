/**
 * Report of what the results window shows: one HTML file that carries its pictures, in
 * French, for a calculation note.
 */
import { formatValue } from './colors';
import type { Combination } from './cases';
import type { Extreme, Place } from './extremes';
import { escapeXml as esc } from './profileSvg';
import type { Unit } from './units';

export interface ReportRow {
  component: string;
  unit: Unit;
  max: Extreme;
  min: Extreme;
}

export interface ReportData {
  file: string;
  mesh: string;
  date: Date;
  result: string;
  quantity: string;
  support: 'NODE' | 'ELNO' | 'ELGA';
  /** component of the pictures, with its unit */
  component: string;
  /** cases displayed: one, or those of an envelope */
  cases: string[];
  envelope: boolean;
  subPoint?: string;
  units: string;
  /** amplification of the deformed shape, when one is drawn */
  amplification?: number;
  /** 3D view, a PNG data URI */
  view: string;
  /** unfolded diagram, an SVG element */
  profile?: { svg: string; caption: string };
  rows: ReportRow[];
  lengthUnit: string;
  cellGroups: string[];
  /** combinations among the displayed cases */
  combinations: Combination[];
}

const SUPPORTS = {
  NODE: 'aux noeuds',
  ELNO: 'par élément aux noeuds',
  ELGA: "par élément aux points d'intégration",
};

/** Number in the French notation. */
export function fr(v: number): string {
  return formatValue(v).replace('.', ',');
}

export function placeText(place: Place, cellGroups: string[], unit: string): string {
  if (place.kind === 'node') {
    return `noeud ${place.node + 1}`;
  }
  const cell = place.kind === 'beam' ? place.beam : place.face;
  const groups = cell.groups.map((g) => cellGroups[g]).join(', ');
  const where = `maille ${cell.number}${groups ? ` (${groups})` : ''}`;
  if (place.kind === 'face') {
    return where;
  }
  const x = fr(place.s * place.beam.axes.length);
  return `${where}, x = ${x}${unit ? ` ${unit}` : ''}`;
}

const STYLE = `
body{font:14px/1.5 'Segoe UI',Helvetica,Arial,sans-serif;color:#1f2328;background:#fff;max-width:1000px;margin:24px auto;padding:0 16px}
h1{font-size:22px;margin:0 0 4px}h2{font-size:16px;margin:28px 0 8px}
table{border-collapse:collapse}td,th{padding:4px 12px 4px 0;text-align:left;vertical-align:top;border-bottom:1px solid #e4e7eb}
th{font-weight:600}td.n{text-align:right;font-variant-numeric:tabular-nums}
img,figure svg{max-width:100%;height:auto;border:1px solid #e4e7eb}figure{margin:0 0 16px}
figcaption,.date{color:#59636e}.warning{border-left:4px solid #d5503a;padding:4px 12px;background:#fdf3f1}
@media print{body{margin:0;max-width:none}figure,table{break-inside:avoid}}`;

export function reportHtml(d: ReportData): string {
  const meta: [string, string][] = [
    ['Fichier', d.file],
    ['Maillage', d.mesh],
    ['Résultat', d.result],
    ['Champ', `${d.quantity} (${SUPPORTS[d.support]})`],
    ['Composante représentée', d.component],
    [
      d.envelope ? `Enveloppe de ${d.cases.length} cas` : 'Cas',
      d.cases.length > 12
        ? `${d.cases[0]} ... ${d.cases[d.cases.length - 1]}`
        : d.cases.join(' ; '),
    ],
  ];
  if (d.subPoint) {
    meta.push(['Sous-points', d.subPoint]);
  }
  meta.push(['Unités', d.units]);
  if (d.amplification !== undefined) {
    meta.push(['Déformée', `amplifiée ${fr(d.amplification)} fois`]);
  }
  const several = d.cases.length > 1;
  const cells = (e: Extreme, unit: Unit) =>
    `<td class="n">${esc(fr(e.value * unit.factor))}</td>` +
    `<td>${esc(placeText(e.place, d.cellGroups, d.lengthUnit))}</td>` +
    (several ? `<td>${esc(d.cases[e.index])}</td>` : '');
  const head = (what: string) => `<th>${what}</th><th>Lieu</th>${several ? '<th>Cas</th>' : ''}`;
  const rows = d.rows.map(
    (r) =>
      `<tr><td>${esc(r.component)}</td><td>${esc(r.unit.label || '-')}</td>` +
      `${cells(r.max, r.unit)}${cells(r.min, r.unit)}</tr>`
  );
  const combined = d.combinations.length
    ? `<h2>Combinaisons</h2>
<p class="warning">Superposition linéaire des résultats du fichier (somme des coefficients par les cas) :
valable pour des calculs linéaires seulement, sans signification pour des résultats non linéaires
(STAT_NON_LINE, contact, câbles, grands déplacements, plasticité).</p>
<table><tr><th>Nom</th><th>Définition : coefficient × résultat (numéro d'ordre)</th></tr>
${d.combinations.map((c) => `<tr><td>${esc(c.name)}</td><td>${esc(terms(c))}</td></tr>`).join('\n')}
</table>`
    : '';
  const profile = d.profile
    ? `<figure>${d.profile.svg}<figcaption>${esc(d.profile.caption)}</figcaption></figure>`
    : '';
  return `<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="UTF-8">
<title>${esc(`Résultats ${d.result} ${d.quantity}`)}</title>
<style>${STYLE}
</style>
</head>
<body>
<h1>Résultats ${esc(d.result)}, ${esc(d.quantity)}</h1>
<p class="date">Établi le ${esc(d.date.toLocaleString('fr-FR'))}</p>
<h2>Données</h2>
<table>
${meta.map(([k, v]) => `<tr><th>${esc(k)}</th><td>${esc(v)}</td></tr>`).join('\n')}
</table>
<h2>Représentation</h2>
<figure><img alt="Vue de la structure" src="${esc(d.view)}"><figcaption>${esc(d.component)}, ${esc(
    d.envelope ? 'enveloppe' : d.cases[0]
  )}</figcaption></figure>
${profile}
<h2>Valeurs extrêmes</h2>
<table>
<tr><th>Composante</th><th>Unité</th>${head('Maximum')}${head('Minimum')}</tr>
${rows.join('\n')}
</table>
<p>Efforts dans le repère local des éléments, champs aux noeuds dans le repère global. Les extrêmes
sont pris aux points où le champ est écrit (extrémités des barres, sommets ou points de Gauss des plaques).</p>
${combined}
</body>
</html>
`;
}

function terms(c: Combination): string {
  return c.terms
    .map((t, k) => {
      const sign = t.coef < 0 ? '− ' : k ? '+ ' : '';
      return `${sign}${String(Math.abs(t.coef)).replace('.', ',')} × ${t.result} (${t.order})`;
    })
    .join(' ');
}
