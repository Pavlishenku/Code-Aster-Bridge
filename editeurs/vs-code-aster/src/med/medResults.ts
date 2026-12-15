/**
 * Reads the result fields of a MED file (as written by code_aster's IMPR_RESU) with
 * h5wasm, in the extension host or its worker: no Python, the same on every platform.
 *
 * Layout read here (MED 3 and 4):
 *   /CHA/<field>                 attributes NCO (components), NOM (16 chars each), MAI
 *   /CHA/<field>/<step>          attributes NDT (order number), NOR, PDT (time, or the
 *                                frequency of a mode)
 *   /CHA/<field>/<step>/<entity> NOE (nodes), NOE.<T> (per element node of the cells of
 *                                type T: ELNO), MAI.<T> (Gauss points or cells: ELGA, ELEM)
 *   .../<entity>/<profile>/CO    values, component after component; within a component,
 *                                entity after entity and point after point
 *   /PROFILS/<profile>/PFL       1-based ids of the entities a profile keeps
 *   /GAUSS/<loc>/GAU             reference coordinates of the Gauss points
 *
 * code_aster names a field after its result (8 characters, padded with '_') followed by
 * the field name: RESB____DEPL, RESB____EFGE_ELNO.
 */
import { attr, dataset, group, h5, h5ready, isHdf5, readMedFile, toInt32 } from './medFile';
import type { H5Group, MedMesh } from './medFile';
import type { FieldInfo, FieldStep, Support } from './resultsTypes';

export type { Support, FieldStep, FieldInfo } from './resultsTypes';

export interface ResultsCatalog {
  mesh: MedMesh;
  fields: FieldInfo[];
}

/** Values of one cell type: `values[((cell * perCell) + point) * ncomp + comp]`, NaN if absent. */
export interface CellValues {
  type: string;
  perCell: number;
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
      for (const key of fg.keys()) {
        const sg = group(fg, key);
        if (!sg) {
          continue;
        }
        steps.push({ key, order: attr(sg, 'NDT') ?? steps.length + 1, time: attr(sg, 'PDT') ?? 0 });
        support ??= sg.keys().length ? supportOf(sg.keys()[0]) : undefined;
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
      fields.push({ name, result, quantity, components, support, steps });
    }
    return { mesh, fields };
  } finally {
    file.close();
  }
}

/** Values of a field at one step. */
export async function readFieldValues(
  path: string,
  mesh: Pick<MedMesh, 'nNodes' | 'blocks'>,
  fieldName: string,
  stepKey: string
): Promise<FieldValues> {
  return (await readFieldSeries(path, mesh, fieldName, [stepKey]))[0];
}

/** Values of a field at several steps, the file opened once (envelopes, evolution curves). */
export async function readFieldSeries(
  path: string,
  mesh: Pick<MedMesh, 'nNodes' | 'blocks'>,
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

function readStep(
  file: H5Group,
  mesh: Pick<MedMesh, 'nNodes' | 'blocks'>,
  fieldName: string,
  stepKey: string
): FieldValues {
  {
    const fg = group(group(file, 'CHA')!, fieldName);
    const sg = fg ? group(fg, stepKey) : null;
    if (!fg || !sg) {
      throw new Error(`field ${fieldName} has no step ${stepKey}`);
    }
    const ncomp = attr(fg, 'NCO') ?? 0;
    const components = splitComponents(textAttr(fg, 'NOM'), ncomp);
    const profiles = group(file, 'PROFILS');
    const gaussLocs = group(file, 'GAUSS');
    const out: FieldValues = {
      field: fieldName,
      stepKey,
      components,
      support: 'NODE',
      cells: [],
    };
    for (const entity of sg.keys()) {
      const eg = group(sg, entity);
      if (!eg) {
        continue;
      }
      const support = supportOf(entity);
      out.support = support;
      for (const pflKey of eg.keys()) {
        const pg = group(eg, pflKey);
        const co = pg ? dataset(pg, 'CO') : null;
        if (!pg || !co) {
          continue;
        }
        const raw = co.value as Float64Array;
        const perEntity = support === 'NODE' ? 1 : (attr(pg, 'NGA') ?? 1);
        const nEnt = raw.length / ncomp / perEntity;
        // entity ids kept by the profile (0-based), identity without a profile
        let ids: Int32Array | null = null;
        const pflName = textAttr(pg, 'PFL') || textAttr(eg, 'PFL') || pflKey;
        if (!pflName.startsWith('MED_NO_PROFILE')) {
          const pfl = profiles ? group(profiles, pflName.replace(/[\0 ]+$/, '')) : null;
          const ds = pfl ? dataset(pfl, 'PFL') : null;
          if (!ds) {
            throw new Error(`profile ${pflName} of field ${fieldName} is missing`);
          }
          ids = toInt32(ds.value).map((v) => v - 1);
        }
        let target: Float64Array;
        let count: number;
        if (support === 'NODE') {
          count = mesh.nNodes;
          target = out.nodes ??= new Float64Array(count * ncomp).fill(NaN);
        } else {
          const type = entity.slice(4);
          const block = mesh.blocks.find((b) => b.type === type);
          if (!block) {
            throw new Error(`field ${fieldName}: the mesh has no cell of type ${type}`);
          }
          count = block.count;
          const cell: CellValues = {
            type,
            perCell: perEntity,
            values: new Float64Array(count * perEntity * ncomp).fill(NaN),
          };
          if (support === 'ELGA') {
            const locName = textAttr(pg, 'GAU').replace(/[\0 ]+$/, '');
            const loc = gaussLocs && locName ? group(gaussLocs, locName) : null;
            const gau = loc ? dataset(loc, 'GAU') : null;
            if (gau) {
              const g = gau.value as Float64Array;
              const dim = Math.max(1, Math.round(g.length / perEntity));
              cell.gauss = Array.from({ length: perEntity }, (_, k) => g[k * dim]);
            }
          }
          out.cells.push(cell);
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
    }
    return out;
  }
}
