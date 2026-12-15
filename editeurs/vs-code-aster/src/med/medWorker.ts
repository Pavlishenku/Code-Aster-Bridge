/**
 * Worker thread that reads MED files (bundled as dist/medWorker.js). Converting a large
 * mesh takes seconds; running it here keeps the extension host responsive, as the
 * Python subprocess did before.
 */
import { parentPort } from 'worker_threads';
import { readMedFile } from './medFile';
import { meshGroups, writeObjFile } from './meshToObj';
import { readFieldSeries, readMedResults } from './medResults';
import { catalogPayload, fieldPayload } from './resultsPayload';
import type { MedRequest, MedResponse } from './medClient';

async function answer(req: MedRequest): Promise<MedResponse> {
  switch (req.kind) {
    case 'obj':
      writeObjFile(await readMedFile(req.med), req.obj);
      return { ok: true };
    case 'groups':
      return { ok: true, groups: meshGroups(await readMedFile(req.med)) };
    case 'results':
      return { ok: true, catalog: catalogPayload(req.med, await readMedResults(req.med)) };
    case 'series': {
      const mesh = await readMedFile(req.med);
      const series = await readFieldSeries(req.med, mesh, req.field, req.steps);
      return { ok: true, series: series.map(fieldPayload) };
    }
  }
}

parentPort!.on('message', async (req: MedRequest) => {
  let res: MedResponse;
  try {
    res = await answer(req);
  } catch (err) {
    res = { ok: false, error: err instanceof Error ? err.message : String(err) };
  }
  parentPort!.postMessage(res);
});
