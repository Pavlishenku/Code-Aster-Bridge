/**
 * Types shared by the MED results reader (extension host) and the results viewer
 * (webview): the field catalogue and the payloads the viewer receives, in a form that
 * survives the webview's message passing (plain arrays, null for an undefined value).
 * Types only: the webview bundle imports this file.
 */

export type Support = 'NODE' | 'ELNO' | 'ELGA';

export interface FieldStep {
  /** Group name of the step under the field. */
  key: string;
  /** Order number (NUME_ORDRE, or the mode number of a modal result). */
  order: number;
  /** Time, or frequency for a modal result. */
  time: number;
}

/**
 * Sub-points of the cells of one type in a field: fibres of a multifibre beam, layers of a
 * multilayer shell (three points per layer: bottom, middle, top), sectors of a pipe.
 */
export interface SubPointLayout {
  /** What tells the layouts of a field apart: cell type, section and count. */
  id: string;
  cellType: string;
  kind: 'fibres' | 'layers' | 'pipe' | 'points';
  /** Sub-points at each point of a cell. */
  count: number;
  /** Section support mesh of the MED file ('' when the file names none). */
  section: string;
  /** Coordinates in the section: y, z of a fibre, thickness position (-1..1) in a shell. */
  positions?: number[][];
}

/**
 * Reduction of the sub-points to one value per point: the largest, the smallest, the
 * largest in absolute value (with its sign), the first or last one (skins of a shell), or
 * a given one, written `<layout id>#<rank from 0>`.
 */
export type SubPointChoice = string;

/** One term of a linear combination, a field at a step times a coefficient. */
export interface CaseTerm {
  field: string;
  step: string;
  coef: number;
}

/** What to read: a step (one term, coefficient 1) or a linear combination. */
export interface CaseRequest {
  key: string;
  terms: CaseTerm[];
}

export interface FieldInfo {
  /** Full MED name, e.g. RESB____EFGE_ELNO. */
  name: string;
  /** code_aster result (first 8 characters, without the padding). */
  result: string;
  /** code_aster field name (DEPL, EFGE_ELNO...). */
  quantity: string;
  components: string[];
  support: Support;
  steps: FieldStep[];
  /** Layouts of the sub-points, absent when every point carries one value. */
  subPoints?: SubPointLayout[];
  /** Why the stored values cannot be shown: the file does not hold what its name says. */
  unusable?: string;
}

export interface BlockPayload {
  /** MED cell type: SE2, SE3, TR3, QU4, ... */
  type: string;
  dim: number;
  nodesPerCell: number;
  /** Corner nodes (the first ones of each cell), for drawing. */
  corners: number;
  count: number;
  /** 0-based node indices, `nodesPerCell` per cell. */
  conn: number[];
  /** Number of each cell: the code_aster cell number written in the file, otherwise
   * its rank in the mesh, blocks in MED type order. */
  numbers: number[];
  /** Groups of each cell (indices in `cellGroups`), empty when none. */
  groups: number[][];
}

export interface MeshPayload {
  name: string;
  /** x, y, z of each node. */
  coords: number[];
  blocks: BlockPayload[];
  cellGroups: string[];
}

export interface CatalogPayload {
  file: string;
  mesh: MeshPayload;
  fields: FieldInfo[];
}

export interface CellValuesPayload {
  type: string;
  perCell: number;
  /** `values[((cell * perCell) + point) * ncomp + comp]`, null where absent. */
  values: (number | null)[];
  gauss?: number[];
  /** Sub-points that were reduced to one value per point, absent when there were none. */
  sub?: number;
}

export interface FieldPayload {
  field: string;
  stepKey: string;
  components: string[];
  support: Support;
  nodes?: (number | null)[];
  cells: CellValuesPayload[];
}
