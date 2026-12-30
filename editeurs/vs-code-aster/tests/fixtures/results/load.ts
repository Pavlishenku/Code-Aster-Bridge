/** Reads a result fixture as the webview receives it, in the tests of the results viewer. */
import * as path from 'path';
import { readCases, readMedResults } from '../../../src/med/medResults';
import { catalogPayload, fieldPayload } from '../../../src/med/resultsPayload';
import type {
  CaseRequest,
  CatalogPayload,
  FieldInfo,
  FieldPayload,
} from '../../../src/med/resultsTypes';

export interface Fixture {
  cat: CatalogPayload;
  field(result: string, quantity: string): FieldInfo;
  cases(requests: CaseRequest[], sub?: string): Promise<FieldPayload[]>;
  /** every step of a field */
  series(result: string, quantity: string, sub?: string): Promise<FieldPayload[]>;
}

// what crosses the webview boundary is JSON: check the payloads survive it
const crossed = <T>(value: T): T => JSON.parse(JSON.stringify(value)) as T;

export async function loadFixture(name: string): Promise<Fixture> {
  const file = path.join(__dirname, name);
  const raw = await readMedResults(file);
  const cat = crossed(catalogPayload(file, raw));
  const field = (result: string, quantity: string) => {
    const f = cat.fields.find((x) => x.result === result && x.quantity === quantity);
    if (!f) {
      throw new Error(`${name} has no ${result} ${quantity}`);
    }
    return f;
  };
  const cases = async (requests: CaseRequest[], sub?: string) =>
    crossed((await readCases(file, raw.mesh, requests, sub)).map(fieldPayload));
  return {
    cat,
    field,
    cases,
    series: (result, quantity, sub) => {
      const f = field(result, quantity);
      return cases(
        f.steps.map((s) => ({ key: s.key, terms: [{ field: f.name, step: s.key, coef: 1 }] })),
        sub
      );
    },
  };
}
