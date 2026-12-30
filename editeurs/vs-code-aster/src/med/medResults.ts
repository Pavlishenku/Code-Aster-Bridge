/**
 * Reads the result fields of a MED file (as written by code_aster's IMPR_RESU) with
 * h5wasm, in the extension host or its worker: no Python, the same on every platform.
 *
 * Layout read here (MED 3 and 4):
 *   /CHA/<field>                 attributes NCO (components), NOM (16 chars each), MAI
 *   /CHA/<field>/<step>          attributes NDT (order number), NOR, PDT (time, or the
 *                                frequency of a mode)
 *   /CHA/<field>/<step>/<entity> NOE (nodes), NOE.<T> (per element node of the cells of
 *                                type T: ELNO), MAI.<T> (Gauss points or cells: ELGA, ELEM),
 *                                STR.<model> (Gauss points of structure elements)
 *   .../<entity>/<profile>/CO    values, component after component; within a component,
 *                                entity after entity and point after point
 *   /PROFILS/<profile>/PFL       1-based ids of the entities a profile keeps
 *   /GAUSS/<loc>/GAU             reference coordinates of the Gauss points; attribute NOM:
 *                                support mesh of the section, for the sub-points
 *   /STRUCT/<model>              attribute GEO: cell type a structure element stands on
 *   /ENS_SUP_MAA/<section>       support mesh whose nodes are the sub-points
 *
 * Sub-points (irceme, ircmpe, ircam1, irelst, irmase): given the CARA_ELEM, IMPR_RESU
 * writes the ELGA fields of multifibre beams, multilayer shells and pipes on structure
 * elements (SP_BEAM, SP_SHELL, SP_PIPE), which repeat the cells of their type in the same
 * order; the values run over the sub-points, then the points, then the cells.
 *
 * code_aster names a field after its result (8 characters, padded with '_') followed by
 * the field name: RESB____DEPL, RESB____EFGE_ELNO.
 */
import { attr, dataset, group, h5, h5ready, isHdf5, readMedFile, toInt32 } from './medFile';
import type { H5Group, MedMesh } from './medFile';
import { combine, isLinearQuantity, reduceSubPoints } from './superposition';
import type {
  CaseRequest,
  FieldInfo,
  FieldStep,
  SubPointChoice,
  SubPointLayout,
  Support,
} from './resultsTypes';

export type { Support, FieldStep, FieldInfo } from './resultsTypes';

export interface ResultsCatalog {
  mesh: MedMesh;
  fields: FieldInfo[];
}

/**
 * Values of one cell type: `values[(((cell * perCell) + point) * sub + k) * ncomp + comp]`,
 * NaN if absent. A type comes several times when its cells carry different sub-points.
 */
export interface CellValues {
  type: string;
  perCell: number;
  /** Sub-points per point (1: none), and their layout. */
  sub: number;
  layout?: string;
  /** Sub-points there were before their reduction to one value per point. */
  reduced?: number;
  values: Float64Array;
  /** ELGA: first reference coordinate of each Gauss point (-1..1 along a segment). */
  gauss?: number[];
}

export interface FieldValues {
  field: string;
  stepKey: string;
  components: string[];
  support: Support;
  /** NODE: `nodes[node * ncomp + comp]`, NaN where the field is not defined. */
  nodes?: Float64Array;
  /** ELNO and ELGA, by MED cell type. */
  cells: CellValues[];
}

/** Text without the padding (spaces, NUL) of the fixed-width MED names. */
const trim = (text: string) => text.replace(/[\0 ]+$/, '');

function textAttr(item: H5Group, name: string): string {
  const a = item.attrs[name];
  const v = a ? a.value : undefined;
  if (typeof v === 'string') {
    return v;
  }
  if (v && ArrayBuffer.isView(v)) {
    return Buffer.from(v as Uint8Array).toString('latin1');
  }
  return '';
}

function splitComponents(text: string, count: number): string[] {
  const out: string[] = [];
  for (let i = 0; i < count; i++) {
    out.push(
      text
        .slice(16 * i, 16 * i + 16)
        .replace(/\0/g, ' ')
        .trim()
    );
  }
  return out;
}

function supportOf(entity: string): Support {
  if (entity === 'NOE') {
    return 'NODE';
  }
  return entity.startsWith('NOE.') ? 'ELNO' : 'ELGA';
}

/** MED cell types (attribute GEO of a structure element model) that carry sub-points. */
const GEOMETRY: Record<number, string> = {
  102: 'SE2',
  103: 'SE3',
  104: 'SE4',
  203: 'TR3',
  204: 'QU4',
  206: 'TR6',
  207: 'TR7',
  208: 'QU8',
  209: 'QU9',
};

/** Cell type an entity of element values stands on. */
function cellTypeOf(file: H5Group, entity: string): string {
  const name = entity.slice(4);
  if (!entity.startsWith('STR.')) {
    return name;
  }
  const models = group(file, 'STRUCT');
  const model = models ? group(models, name) : null;
  const type = model ? GEOMETRY[attr(model, 'GEO') ?? 0] : undefined;
  if (!type) {
    throw new Error(`structure element ${name}: cell type not known`);
  }
  return type;
}

/** Layout of the sub-points of a localisation: kind of section and positions in it. */
function layoutOf(file: H5Group, loc: H5Group | null, type: string, count: number): SubPointLayout {
  const section = loc ? trim(textAttr(loc, 'NOM')) : '';
  const layout: SubPointLayout = {
    id: `${type}:${section || count}`,
    cellType: type,
    kind: section.startsWith('SECT_BEAM')
      ? 'fibres'
      : section.startsWith('SECT_SHELL')
        ? 'layers'
        : section.startsWith('SECT_PIPE')
          ? 'pipe'
          : 'points',
    count,
    section,
  };
  const supports = group(file, 'ENS_SUP_MAA');
  const mesh = supports && section ? group(supports, section) : null;
  const step = mesh?.keys()[0];
  const nodes = mesh && step ? group(group(mesh, step)!, 'NOE') : null;
  const coo = nodes ? dataset(nodes, 'COO') : null;
  if (coo) {
    // stored coordinate after coordinate
    const xs = coo.value as Float64Array;
    const dim = xs.length / count;
    if (!Number.isInteger(dim)) {
      throw new Error(`section ${section}: ${xs.length} coordinates for ${count} sub-points`);
    }
    layout.positions = Array.from({ length: count }, (_, k) =>
      Array.from({ length: dim }, (__, c) => xs[c * count + k])
    );
  }
  return layout;
}

function openFile(path: string) {
  if (!isHdf5(path)) {
    throw new Error(`${path} could not be read as an HDF5/MED file (no HDF5 signature)`);
  }
  return new (h5().File)(path, 'r');
}

/** Mesh and list of the result fields of a MED file. */
export async function readMedResults(path: string): Promise<ResultsCatalog> {
  const mesh = await readMedFile(path);
  await h5ready();
  const file = openFile(path);
  try {
    const fields: FieldInfo[] = [];
    const cha = group(file, 'CHA');
    for (const name of cha ? cha.keys() : []) {
      const fg = group(cha!, name);
      if (!fg) {
        continue;
      }
      const ncomp = attr(fg, 'NCO') ?? 0;
      const components = splitComponents(textAttr(fg, 'NOM'), ncomp);
      const steps: FieldStep[] = [];
      let support: Support | undefined;
      let subPoints: SubPointLayout[] | undefined;
      for (const key of fg.keys()) {
        const sg = group(fg, key);
        if (!sg) {
          continue;
        }
        steps.push({ key, order: attr(sg, 'NDT') ?? steps.length + 1, time: attr(sg, 'PDT') ?? 0 });
        support ??= sg.keys().length ? supportOf(sg.keys()[0]) : undefined;
        subPoints ??= support && support !== 'NODE' ? layoutsOf(file, mesh, sg, ncomp, name) : [];
      }
      if (!support || steps.length === 0) {
        continue;
      }
      steps.sort((a, b) => a.order - b.order || a.time - b.time);
      // IMPR_CONCEPT(REPERE_LOCAL='ELNO') writes the local axes of the elements as
      // RepLocal_X, RepLocal_Y, RepLocal_Z, outside any result.
      const local = /^RepLocal_[XYZ]$/.test(name);
      const result = local ? 'RepLocal' : name.slice(0, 8).replace(/_+$/, '');
      const quantity = local ? name : name.slice(8);
      const info: FieldInfo = { name, result, quantity, components, support, steps };
      if (subPoints?.length) {
        info.subPoints = subPoints;
      }
      fields.push(info);
    }
    fields.forEach((f) => {
      f.unusable = lostSubPoints(f, fields);
    });
    return { mesh, fields };
  } finally {
    file.close();
  }
}

/** Fields that have a value per sub-point on multifibre beams and multilayer shells. */
const PER_SUB_POINT = /^(SIEF|SIGM|SIEQ|EPSI|EPME|EPSG|EPMG|EPSP|EPVC|EPEQ|EPMQ|EPGQ|VARI|DERA)_/;

/**
 * Element node fields with sub-points are not written correctly by IMPR_RESU
 * (FORMAT='MED', checked with code_aster 18.2.1): the first values, sub-point after
 * sub-point, take the places of the nodes, the others are lost, without a message. Nothing
 * in the field shows it; the Gauss point fields of the same result reveal the sub-points.
 */
function lostSubPoints(f: FieldInfo, fields: FieldInfo[]): string | undefined {
  const per = fields.some((x) => x.result === f.result && x.subPoints?.length);
  return f.support === 'ELNO' && !f.subPoints && per && PER_SUB_POINT.test(f.quantity)
    ? `${f.quantity} has sub-points here, which IMPR_RESU does not write correctly in a ` +
        'MED file at the element nodes: use the field at the Gauss points (..._ELGA)'
    : undefined;
}

type Mesh = Pick<MedMesh, 'nNodes' | 'blocks'>;

/** Values of a field at one step. */
export async function readFieldValues(
  path: string,
  mesh: Mesh,
  fieldName: string,
  stepKey: string
): Promise<FieldValues> {
  return (await readFieldSeries(path, mesh, fieldName, [stepKey]))[0];
}

/** Values of a field at several steps, the file opened once (envelopes, evolution curves). */
export async function readFieldSeries(
  path: string,
  mesh: Mesh,
  fieldName: string,
  stepKeys: string[]
): Promise<FieldValues[]> {
  await h5ready();
  const file = openFile(path);
  try {
    return stepKeys.map((key) => readStep(file, mesh, fieldName, key));
  } finally {
    file.close();
  }
}

/**
 * Values of several cases, each a step or a linear combination of steps, one value per
 * point: the sub-points are reduced after the combination.
 */
export async function readCases(
  path: string,
  mesh: Mesh,
  cases: CaseRequest[],
  choice: SubPointChoice = 'max'
): Promise<FieldValues[]> {
  await h5ready();
  const file = openFile(path);
  try {
    // a step used by several combinations is read once, then dropped after its last use
    const uses = new Map<string, number>();
    const id = (t: { field: string; step: string }) => `${t.field}|${t.step}`;
    cases.forEach((c) => c.terms.forEach((t) => uses.set(id(t), (uses.get(id(t)) ?? 0) + 1)));
    const kept = new Map<string, FieldValues>();
    const read = (t: { field: string; step: string }): FieldValues => {
      const key = id(t);
      const values = kept.get(key) ?? readStep(file, mesh, t.field, t.step);
      const left = uses.get(key)! - 1;
      uses.set(key, left);
      if (left > 0) {
        kept.set(key, values);
      } else {
        kept.delete(key);
      }
      return values;
    };
    return cases.map((c) => {
      const plain = c.terms.length === 1 && c.terms[0].coef === 1;
      if (plain) {
        return reduceSubPoints({ ...read(c.terms[0]), stepKey: c.key }, choice);
      }
      for (const t of c.terms) {
        if (!isLinearQuantity(t.field.slice(8))) {
          throw new Error(
            `${t.field.slice(8)} is not linear in the loads: it cannot be combined, ` +
              'combine the forces or stresses it comes from'
          );
        }
      }
      const terms = c.terms.map((t) => ({ coef: t.coef, values: read(t) }));
      return reduceSubPoints(combine(terms, c.key), choice);
    });
  } finally {
    file.close();
  }
}

/** 0-based ids kept by the profile of a stored block of values, null without a profile. */
function profileIds(file: H5Group, key: string, field: string) {
  // the block is named after its profile; the PFL attribute of the entity names one of
  // them only, and would give the cells of the first profile to all the others
  const name = trim(key);
  if (name.startsWith('MED_NO_PROFILE')) {
    return null;
  }
  const profiles = group(file, 'PROFILS');
  const pfl = profiles ? group(profiles, name) : null;
  const ds = pfl ? dataset(pfl, 'PFL') : null;
  if (!ds) {
    throw new Error(`profile ${name} of field ${field} is missing`);
  }
  return toInt32(ds.value).map((v) => v - 1);
}

interface Points {
  type: string;
  perCell: number;
  gauss?: number[];
  layout?: SubPointLayout;
}

/**
 * Points and sub-points of a stored block of element values. `total` values per cell and
 * component are stored, which NGA counts as points x sub-points (ircam1). Their number of
 * points is that of the localisation (NBR), or of the nodes of the cell for ELNO.
 */
function pointsOf(
  file: H5Group,
  mesh: Mesh,
  entity: string,
  pg: H5Group,
  support: Support,
  total: number,
  fieldName: string
): Points {
  const nga = attr(pg, 'NGA') ?? 1;
  const type = cellTypeOf(file, entity);
  const block = mesh.blocks.find((b) => b.type === type);
  if (!block) {
    throw new Error(`field ${fieldName}: the mesh has no cell of type ${type}`);
  }
  const locs = group(file, 'GAUSS');
  const locName = trim(textAttr(pg, 'GAU'));
  const loc = locs && locName ? group(locs, locName) : null;
  let perCell = nga;
  let gauss: number[] | undefined;
  if (support === 'ELNO') {
    if (nga > block.nodesPerCell && nga % block.nodesPerCell === 0) {
      perCell = block.nodesPerCell;
    }
  } else if (loc) {
    perCell = attr(loc, 'NBR') ?? nga;
    const gau = dataset(loc, 'GAU');
    const g = (gau?.value ?? []) as Float64Array;
    const dim = Math.max(1, Math.round(g.length / perCell));
    let run = 1;
    if (total === perCell) {
      // without CARA_ELEM: a Gauss point may be repeated for each of its sub-points
      const same = (k: number) =>
        Array.from({ length: dim }, (_, i) => i).every((i) => g[k * dim + i] === g[i]);
      while (run < perCell && g.length && same(run)) {
        run++;
      }
      run = perCell % run === 0 ? run : 1;
      perCell /= run;
    }
    gauss = g.length ? Array.from({ length: perCell }, (_, k) => g[k * run * dim]) : undefined;
  }
  const sub = total / perCell;
  if (!Number.isInteger(sub)) {
    throw new Error(`field ${fieldName}: ${total} values per cell for ${perCell} points`);
  }
  if (sub === 1) {
    return { type, perCell, gauss };
  }
  return { type, perCell, gauss, layout: layoutOf(file, loc, type, sub) };
}

/** Distinct sub-point layouts of the element values stored under a step. */
function layoutsOf(
  file: H5Group,
  mesh: Mesh,
  sg: H5Group,
  ncomp: number,
  fieldName: string
): SubPointLayout[] {
  const out: SubPointLayout[] = [];
  for (const { entity, key, pg } of storedBlocks(sg)) {
    const support = supportOf(entity);
    const block = mesh.blocks.find((b) => b.type === cellTypeOf(file, entity));
    if (support === 'NODE' || !block) {
      continue;
    }
    const cells = profileIds(file, key, fieldName)?.length ?? block.count;
    const total = (dataset(pg, 'CO')!.shape?.[0] ?? 0) / ncomp / cells;
    const { layout } = pointsOf(file, mesh, entity, pg, support, total, fieldName);
    if (layout && !out.some((l) => l.id === layout.id)) {
      out.push(layout);
    }
  }
  return out;
}

function readStep(file: H5Group, mesh: Mesh, fieldName: string, stepKey: string): FieldValues {
  const fg = group(group(file, 'CHA')!, fieldName);
  const sg = fg ? group(fg, stepKey) : null;
  if (!fg || !sg) {
    throw new Error(`field ${fieldName} has no step ${stepKey}`);
  }
  const ncomp = attr(fg, 'NCO') ?? 0;
  const components = splitComponents(textAttr(fg, 'NOM'), ncomp);
  const out: FieldValues = { field: fieldName, stepKey, components, support: 'NODE', cells: [] };
  for (const { entity, key, pg } of storedBlocks(sg)) {
    const support = supportOf(entity);
    out.support = support;
    const raw = dataset(pg, 'CO')!.value as Float64Array;
    const ids = profileIds(file, key, fieldName);
    let target: Float64Array;
    let perEntity = 1;
    let nEnt: number;
    if (support === 'NODE') {
      nEnt = raw.length / ncomp;
      target = out.nodes ??= new Float64Array(mesh.nNodes * ncomp).fill(NaN);
    } else {
      const block = mesh.blocks.find((b) => b.type === cellTypeOf(file, entity));
      nEnt = ids ? ids.length : (block?.count ?? 0);
      perEntity = raw.length / ncomp / nEnt;
      const pts = pointsOf(file, mesh, entity, pg, support, perEntity, fieldName);
      const sub = pts.layout?.count ?? 1;
      const layout = pts.layout?.id;
      // cells of the same kind may be stored in several blocks: gathered
      let cell = out.cells.find(
        (c) => c.type === pts.type && c.perCell === pts.perCell && c.layout === layout
      );
      if (!cell) {
        const size = block!.count * perEntity * ncomp;
        const values = new Float64Array(size).fill(NaN);
        cell = { type: pts.type, perCell: pts.perCell, sub, layout, values, gauss: pts.gauss };
        out.cells.push(cell);
      }
      target = cell.values;
    }
    for (let c = 0; c < ncomp; c++) {
      for (let e = 0; e < nEnt; e++) {
        const id = ids ? ids[e] : e;
        for (let p = 0; p < perEntity; p++) {
          target[(id * perEntity + p) * ncomp + c] = raw[(c * nEnt + e) * perEntity + p];
        }
      }
    }
  }
  return out;
}

/** The blocks of values stored under a step: one per entity and profile. */
function storedBlocks(sg: H5Group) {
  const out: { entity: string; key: string; pg: H5Group }[] = [];
  for (const entity of sg.keys()) {
    const eg = group(sg, entity);
    for (const key of eg ? eg.keys() : []) {
      const pg = group(eg!, key);
      if (pg && dataset(pg, 'CO')) {
        out.push({ entity, key, pg });
      }
    }
  }
  return out;
}
