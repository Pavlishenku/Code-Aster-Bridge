/** Exchanges with the extension host (src/ResultsViewer.ts). */
import type { CaseRequest, CatalogPayload, FieldPayload } from '../../../src/med/resultsTypes';
import { caseId } from './core/cases';

interface VsCodeApi {
  postMessage(message: unknown): void;
}
declare function acquireVsCodeApi(): VsCodeApi;
const vscode = acquireVsCodeApi();

const cache = new Map<string, FieldPayload>();
const waiting = new Map<
  number,
  { resolve: (v: FieldPayload[]) => void; reject: (e: Error) => void }
>();
let nextId = 1;

/** Values of the cases, read once; `sub` says what to take of the sub-points. */
export async function fetchCases(cases: CaseRequest[], sub: string): Promise<FieldPayload[]> {
  const idOf = (c: CaseRequest) => `${sub}|${caseId(c)}`;
  const missing = cases.filter((c) => !cache.has(idOf(c)));
  if (missing.length) {
    const id = nextId++;
    const data = await new Promise<FieldPayload[]>((resolve, reject) => {
      waiting.set(id, { resolve, reject });
      vscode.postMessage({ type: 'cases', id, cases: missing, sub: sub || undefined });
    });
    data.forEach((d, k) => cache.set(idOf(missing[k]), d));
  }
  return cases.map((c) => cache.get(idOf(c))!);
}

export function clearCache(): void {
  cache.clear();
}

/** Asks the user where to write an exported file. */
export function save(name: string, content: { text: string } | { base64: string }): void {
  vscode.postMessage({ type: 'save', name, ...content });
}

export function copy(text: string): void {
  vscode.postMessage({ type: 'copy', text });
}

export function storeCombinations(combinations: unknown[]): void {
  // through JSON: a coefficient being typed (NaN) becomes null
  vscode.postMessage({
    type: 'combinations',
    combinations: JSON.parse(JSON.stringify(combinations)),
  });
}

export function connect(on: {
  catalog: (c: CatalogPayload, combinations: unknown) => void;
  error: (message: string) => void;
}): void {
  window.addEventListener('message', (event: MessageEvent) => {
    const msg = event.data;
    if (msg.type === 'catalog') {
      on.catalog(msg.catalog as CatalogPayload, msg.combinations);
    } else if (msg.type === 'cases') {
      waiting.get(msg.id)?.resolve(msg.data as FieldPayload[]);
      waiting.delete(msg.id);
    } else if (msg.type === 'error') {
      waiting.get(msg.id)?.reject(new Error(msg.message));
      waiting.delete(msg.id);
      on.error(msg.message);
    }
  });
  vscode.postMessage({ type: 'ready' });
}
