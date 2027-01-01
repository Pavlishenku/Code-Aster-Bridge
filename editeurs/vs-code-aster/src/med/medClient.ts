/**
 * Runs MED file work in a worker thread (dist/medWorker.js), one worker per request.
 * Kept free of h5wasm so the extension bundle does not carry it; only the worker does.
 */
import * as path from 'path';
import { Worker } from 'worker_threads';
import type { MeshGroupsPayload } from './meshToObj';
import type { CaseRequest, CatalogPayload, FieldPayload, SubPointChoice } from './resultsTypes';

export type MedRequest =
  | { kind: 'obj'; med: string; obj: string }
  | { kind: 'groups'; med: string }
  | { kind: 'results'; med: string }
  | { kind: 'cases'; med: string; cases: CaseRequest[]; sub?: SubPointChoice };

export type MedResponse =
  | {
      ok: true;
      groups?: MeshGroupsPayload;
      catalog?: CatalogPayload;
      series?: FieldPayload[];
    }
  | { ok: false; error: string };

function run(req: MedRequest): Promise<MedResponse> {
  return new Promise((resolve, reject) => {
    const worker = new Worker(path.join(__dirname, 'medWorker.js'));
    worker.once('message', (res: MedResponse) => {
      void worker.terminate();
      resolve(res);
    });
    worker.once('error', (err) => {
      void worker.terminate();
      reject(err);
    });
    worker.postMessage(req);
  });
}

async function ask(req: MedRequest): Promise<Extract<MedResponse, { ok: true }>> {
  const res = await run(req);
  if (!res.ok) {
    throw new Error(res.error);
  }
  return res;
}

/** Converts a MED file to the viewer's .obj, written to `obj`. */
export async function convertMedToObj(med: string, obj: string): Promise<void> {
  await ask({ kind: 'obj', med, obj });
}

/** Group names of a MED file by kind, for the study generator. */
export async function readMeshGroups(med: string): Promise<MeshGroupsPayload> {
  return (await ask({ kind: 'groups', med })).groups!;
}

/** Mesh and result fields of a MED file, for the results viewer. */
export async function readResultsCatalog(med: string): Promise<CatalogPayload> {
  return (await ask({ kind: 'results', med })).catalog!;
}

/** Values of steps or of linear combinations of steps, for the results viewer. */
export async function readResultsCases(
  med: string,
  cases: CaseRequest[],
  sub?: SubPointChoice
): Promise<FieldPayload[]> {
  return (await ask({ kind: 'cases', med, cases, sub })).series!;
}
