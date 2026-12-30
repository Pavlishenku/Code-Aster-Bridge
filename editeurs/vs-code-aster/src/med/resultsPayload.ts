/**
 * Converts what the MED results reader returns into the payloads of the results viewer
 * (src/med/resultsTypes.ts).
 */
import type { FieldValues, ResultsCatalog } from './medResults';
import type { BlockPayload, CatalogPayload, CellValuesPayload, FieldPayload } from './resultsTypes';

function plain(values: ArrayLike<number>): (number | null)[] {
  return Array.from(values, (v) => (Number.isFinite(v) ? v : null));
}

export function catalogPayload(file: string, catalog: ResultsCatalog): CatalogPayload {
  const mesh = catalog.mesh;
  const groupIndex = new Map<string, number>();
  const cellGroups: string[] = [];
  const groupsOfFamily = (fam: number): number[] =>
    (mesh.groupsOfFamily.get(fam) ?? []).map((g) => {
      let k = groupIndex.get(g);
      if (k === undefined) {
        k = cellGroups.length;
        groupIndex.set(g, k);
        cellGroups.push(g);
      }
      return k;
    });
  // without stored numbers, cells are ranked as MED orders the types: points, segments,
  // faces, volumes, and by node count within a dimension
  const order = [...mesh.blocks].sort((a, b) => a.dim - b.dim || a.nodesPerCell - b.nodesPerCell);
  const firstOf = new Map<string, number>();
  let rank = 1;
  for (const b of order) {
    firstOf.set(b.type, rank);
    rank += b.count;
  }
  const blocks: BlockPayload[] = mesh.blocks.map((b) => {
    const first = firstOf.get(b.type)!;
    const block: BlockPayload = {
      type: b.type,
      dim: b.dim,
      nodesPerCell: b.nodesPerCell,
      corners: b.corners,
      count: b.count,
      conn: Array.from(b.conn),
      numbers: b.num ? Array.from(b.num) : Array.from({ length: b.count }, (_, i) => first + i),
      groups: Array.from(b.fam, (f) => groupsOfFamily(f)),
    };
    return block;
  });
  return {
    file,
    mesh: { name: mesh.name, coords: Array.from(mesh.coords), blocks, cellGroups },
    fields: catalog.fields,
  };
}

/** Values for the webview, one value per point (sub-points reduced: superposition.ts). */
export function fieldPayload(values: FieldValues): FieldPayload {
  // cells of one type whose sections differ carry different sub-points: once reduced, they
  // fill one array, each its own cells
  const cells: CellValuesPayload[] = [];
  for (const c of values.cells) {
    if (c.sub > 1) {
      throw new Error(`${values.field}: ${c.sub} sub-points per point are left in the values`);
    }
    const same = cells.find((x) => x.type === c.type && x.perCell === c.perCell);
    if (same) {
      c.values.forEach((v, i) => {
        if (Number.isFinite(v)) {
          same.values[i] = v;
        }
      });
    } else {
      const { type, perCell, gauss, reduced } = c;
      cells.push({ type, perCell, values: plain(c.values), gauss, sub: reduced });
    }
  }
  return {
    field: values.field,
    stepKey: values.stepKey,
    components: values.components,
    support: values.support,
    nodes: values.nodes ? plain(values.nodes) : undefined,
    cells,
  };
}
