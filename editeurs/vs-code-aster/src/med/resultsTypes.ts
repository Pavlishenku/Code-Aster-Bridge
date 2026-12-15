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
}

export interface FieldPayload {
  field: string;
  stepKey: string;
  components: string[];
  support: Support;
  nodes?: (number | null)[];
  cells: CellValuesPayload[];
}
