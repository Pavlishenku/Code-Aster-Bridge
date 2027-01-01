/**
 * The results window in a real VS Code: opens MED fixtures, uses the profile, the
 * sub-points, the combinations and the exports as a user does, and checks what is shown and
 * written against statics (see the .comm of the fixtures). Screenshots go to
 * out-test/screenshots.
 *
 *   npm run test:results:vscode            (a display is needed)
 *   npm run test:results:vscode:headless   (Linux, under xvfb-run)
 */
const assert = require('assert/strict');
const fs = require('fs');
const path = require('path');
const { ROOT, openVsCode, runCommand } = require('./vscodeWindow.cjs');

const FIXTURES = path.join(ROOT, 'tests/fixtures/results');
const SHOTS = path.join(ROOT, 'out-test/screenshots');

const near = (a, b, what, tol = 1e-6) =>
  assert.ok(Math.abs(a - b) <= tol * Math.max(1, Math.abs(b)), `${what}: ${a}, expected ${b}`);

async function main() {
  fs.mkdirSync(SHOTS, { recursive: true });
  const files = ['chain.rmed', 'sub.rmed'].map((f) => path.join(FIXTURES, f));
  const vs = await openVsCode(files);
  const { page, app, folder } = vs;
  const errors = [];
  page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  const shot = (name) => page.screenshot({ path: path.join(SHOTS, `${name}.png`) });
  const step = async (name, run) => {
    await run();
    console.log(`ok - ${name}`);
  };

  /** Opens the results of a file from the explorer; resolves to the frame of the window. */
  const open = async (file) => {
    await page.locator('.explorer-folders-view .monaco-list-row', { hasText: file }).click();
    await page.waitForTimeout(800);
    await runCommand(page, 'Open results viewer');
    await page.locator('.tab', { hasText: `Results: ${file}` }).waitFor();
    // the windows of the other files stay loaded, hidden: take the one in sight
    const inSight = async (frame) => {
      for (let f = frame; f.parentFrame(); f = f.parentFrame()) {
        if (!(await (await f.frameElement()).isVisible())) {
          return false;
        }
      }
      return (await frame.$('#bar')) !== null;
    };
    const end = Date.now() + 30000;
    while (Date.now() < end) {
      for (const f of page.frames()) {
        const text = (await inSight(f).catch(() => false)) ? await f.textContent('#status') : '';
        if (text && !text.startsWith('Reading')) {
          return f;
        }
      }
      await page.waitForTimeout(200);
    }
    throw new Error(`no results shown for ${file}`);
  };

  /** Runs an action that asks where to save; accepts the proposed name; returns the file. */
  const saved = async (action) => {
    const before = new Set(fs.readdirSync(folder));
    await action();
    const input = page.locator('.quick-input-widget input').first();
    await input.waitFor({ state: 'visible' });
    await page.waitForTimeout(400);
    await page.keyboard.press('Enter');
    const end = Date.now() + 15000;
    for (;;) {
      const name = fs.readdirSync(folder).find((f) => !before.has(f));
      if (name && fs.statSync(path.join(folder, name)).size > 0) {
        await page.waitForTimeout(200);
        return { name, data: fs.readFileSync(path.join(folder, name)) };
      }
      assert.ok(Date.now() < end, 'the file was not written');
      await page.waitForTimeout(100);
    }
  };

  const settle = async (frame) => {
    await frame.waitForFunction(
      () => !document.querySelector('#status').textContent.startsWith('Reading')
    );
    await page.waitForTimeout(250);
  };
  const choose = async (frame, id, label) => {
    await frame.locator(`#${id}`).selectOption({ label });
    await settle(frame);
  };
  const labels = (frame, id) =>
    frame.locator(`#${id} option`).evaluateAll((all) => all.map((o) => o.textContent.trim()));
  const status = (frame) => frame.textContent('#status');

  /** Rows of a saved table, header first, numbers read. */
  const table = (text) =>
    text
      .trimEnd()
      .split('\r\n')
      .map((r) => r.split(';'));

  try {
    const w = await open('chain.rmed');

    await step('the forces of the file are shown', async () => {
      await choose(w, 'result', 'RESG');
      await choose(w, 'field', 'EFGE_ELNO');
      await choose(w, 'comp', 'MFY');
      await choose(w, 'units', 'N, m shown in kN, mm, MPa');
      assert.match(await status(w), /^RESG EFGE_ELNO \(ELNO\) - order 1/);
      await shot('1-diagram');
    });

    await step('the profile of a group follows its bars, some of them reversed', async () => {
      await w.locator('#showProfile').click();
      await choose(w, 'chainSource', 'group MIXTE');
      assert.match(await w.textContent('#chainHint'), /^6 bars, length 11\.6\S* m, 3 met against/);
      await shot('2-profile');
    });

    // moment at the abscissa x of the chain under G: P = 10 kN at the tip (x = 7 m), F = 3 kN
    // horizontal at the middle of the leg (z = 5 m)
    const clamp = 10 * 7 + 3 * 5;
    await step('the read-out and the table give the statics of the cantilever', async () => {
      const box = await w.locator('#plot').boundingBox();
      await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
      await page.waitForTimeout(200);
      assert.match(await w.textContent('#plotTip'), /x = \S+ m\ncell #\d+.*: MFY = \S+ kN\.m/);
      await shot('3-readout');
      const csv = await saved(() => w.locator('#profileCsv').click());
      const rows = table(csv.data.toString('utf8'));
      assert.deepEqual(rows[0], ['abscissa (m)', 'cell', 'node', 'MFY (kN.m)']);
      const values = rows.slice(1).map((r) => Number(r[3]));
      // clamp, z = 2, top of the mast, middle of the leg, end of the leg, arm, tip
      const exact = [clamp, 79, 79, 73, 73, 55, 55, 40, 40, 20, 20, 0];
      assert.equal(values.length, 12);
      exact.forEach((v, i) => near(values[i], v, `row ${i + 1}`));
    });

    await step('the table is copied to the clipboard', async () => {
      await w.locator('#profileCopy').click();
      await page.waitForTimeout(400);
      const text = await app.evaluate(({ clipboard }) => clipboard.readText());
      assert.match(text, /^abscissa \(m\)\tcell\tnode\tMFY \(kN\.m\)\r?\n0\t\d+\t1\t85/);
    });

    await step('the diagram is saved as SVG and PNG', async () => {
      const svg = (await saved(() => w.locator('#profileSvg').click())).data.toString('utf8');
      assert.match(svg, /^<svg [^>]*xmlns="http:\/\/www\.w3\.org\/2000\/svg"/);
      assert.match(svg, />85<\/text>/);
      fs.writeFileSync(path.join(SHOTS, 'profile.svg'), svg);
      const png = (await saved(() => w.locator('#profilePng').click())).data;
      assert.equal(png.toString('latin1', 1, 4), 'PNG');
      assert.equal(png.readUInt32BE(16), 2000); // 1000 x scale 2
      fs.writeFileSync(path.join(SHOTS, 'profile.png'), png);
    });

    await step('a chain is made of two nodes picked in the view', async () => {
      await choose(w, 'chainSource', 'pick nodes');
      const box = await w.locator('#view').boundingBox();
      // where the node is: the tooltip of the view names it; then a real click
      const at = async (node) => {
        const place = await w.evaluate((wanted) => {
          const view = document.querySelector('#view');
          const tip = document.querySelector('#tip');
          const r = view.getBoundingClientRect();
          for (let y = 6; y < r.height; y += 6) {
            for (let x = 6; x < r.width; x += 6) {
              const where = { clientX: r.left + x, clientY: r.top + y, bubbles: true };
              view.dispatchEvent(new MouseEvent('mousemove', where));
              if (!tip.hidden && new RegExp(`^node #${wanted}\\b`, 'i').test(tip.textContent)) {
                return { x, y };
              }
            }
          }
          return undefined;
        }, node);
        assert.ok(place, `node ${node} not met in the view`);
        await page.mouse.click(box.x + place.x, box.y + place.y);
        await page.waitForTimeout(150);
      };
      await at(7);
      assert.match(await w.textContent('#chainHint'), /^from node #7/);
      await at(1);
      assert.match(await w.textContent('#chainHint'), /^6 bars/);
      await shot('4-picked-nodes');
      await choose(w, 'chainSource', 'group MIXTE');
    });

    await step('a combination equals the case solved with its loads', async () => {
      await w.locator('#showCombos').click();
      assert.match(await w.textContent('#comboNote'), /linear superposition/i);
      await w.locator('#addCombo').click();
      const row = w.locator('.combo').first();
      await row.locator('.name').fill('ELU');
      const typed = async (field, text) => {
        await field.click({ clickCount: 3 });
        await page.keyboard.type(text);
      };
      await typed(row.locator('.coef').first(), '1.35');
      await row.locator('.term select').first().selectOption('RESG');
      await row.locator('button', { hasText: '+' }).click();
      const second = w.locator('.combo').first().locator('.term').nth(1);
      await second.locator('select').selectOption('RESQ');
      await typed(second.locator('.coef'), '1.5');
      await page.keyboard.press('Tab');
      await settle(w);
      await choose(w, 'step', 'ELU');
      assert.match(await status(w), /- ELU - linear superposition/);
      await choose(w, 'comp', 'MT');
      const combined = table((await saved(() => w.locator('#profileCsv').click())).data.toString());
      await shot('5-combination');
      await choose(w, 'result', 'RESU');
      await choose(w, 'field', 'EFGE_ELNO');
      await choose(w, 'comp', 'MT');
      const solved = table((await saved(() => w.locator('#profileCsv').click())).data.toString());
      assert.equal(combined.length, 13);
      let largest = 0;
      combined.slice(1).forEach((r, i) => {
        near(Number(r[3]), Number(solved[i + 1][3]), `MT, row ${i + 1}`, 1e-8);
        largest = Math.max(largest, Math.abs(Number(r[3])));
      });
      near(largest, 1.5 * 2 * 7, 'torsion of the mast'); // 1.5 x 2 kN x 7 m
    });

    await step('the envelope of two combinations and the report', async () => {
      await choose(w, 'result', 'RESG');
      await choose(w, 'field', 'EFGE_ELNO');
      await choose(w, 'comp', 'MFY');
      await w.locator('#addCombo').click();
      const row = w.locator('.combo').nth(1);
      await row.locator('.name').fill('ELS');
      await row.locator('.name').blur();
      await settle(w);
      await choose(w, 'envelope', 'combinations');
      assert.match(await status(w), /envelope of ELU, ELS - linear superposition/);
      await shot('6-envelope');
      await w.locator('#showExport').click();
      const image = await saved(() => w.locator('#exportPng').click());
      assert.equal(image.data.toString('latin1', 1, 4), 'PNG');
      fs.writeFileSync(path.join(SHOTS, 'view.png'), image.data);
      const report = await saved(() => w.locator('#exportReport').click());
      const html = report.data.toString('utf8');
      fs.writeFileSync(path.join(SHOTS, 'report.html'), html);
      const text = html.replace(/<style[^]*?<\/style>|<svg[^]*?<\/svg>|<[^>]+>/g, ' ');
      assert.match(report.name, /\.html$/);
      assert.match(text, /1,35 × RESG \(1\) \+ 1,5 × RESQ \(1\)/);
      assert.match(text, /114,8/); // 1.35 x 85 kN.m at the clamp
      assert.ok(!/(src|href)="https?:/.test(html), 'the report fetches nothing');
    });

    await step('the combinations are kept when the window is closed', async () => {
      await page.keyboard.press('Control+w');
      await page.locator('.tab', { hasText: 'Results: chain.rmed' }).waitFor({ state: 'detached' });
      const again = await open('chain.rmed');
      const choices = await labels(again, 'step');
      assert.deepEqual(choices.slice(-2), ['ELU', 'ELS']);
    });

    await step('the sub-points of beams and shells can be chosen', async () => {
      const s = await open('sub.rmed');
      await choose(s, 'field', 'SIEF_ELGA');
      await choose(s, 'comp', 'SIXX');
      await choose(s, 'units', 'N, m shown in kN, mm, MPa');
      const choices = await labels(s, 'sub');
      assert.ok(
        choices.some((c) => /^fibre 6 \(y = 0\.1, z = 0\.2\)/.test(c)),
        choices.join('|')
      );
      assert.ok(
        choices.some((c) => /^layer 2 top/.test(c)),
        choices.join('|')
      );
      assert.match(await status(s), /max of the sub-points/);
      await shot('7-sub-points');
      await s.locator('#sub').selectOption({ label: choices.find((c) => /^fibre 6 /.test(c)) });
      await settle(s);
      assert.match(await status(s), /fibre 6 \(y = 0\.1, z = 0\.2\)/);
      await shot('8-one-fibre');
      await choose(s, 'field', 'SIEF_ELNO');
      assert.match(await status(s), /has sub-points here.*use the field at the Gauss points/);
      // nothing of the previous field is left in the view: hovering a beam gives no value
      const drawn = await s.evaluate(() => {
        const view = document.querySelector('#view');
        const tip = document.querySelector('#tip');
        const r = view.getBoundingClientRect();
        const out = [];
        for (let y = 6; y < r.height; y += 6) {
          for (let x = 6; x < r.width; x += 12) {
            const where = { clientX: r.left + x, clientY: r.top + y, bubbles: true };
            view.dispatchEvent(new MouseEvent('mousemove', where));
            if (!tip.hidden && /=/.test(tip.textContent)) {
              out.push(tip.textContent);
            }
          }
        }
        return out;
      });
      assert.deepEqual(drawn, []);
      await shot('9-refused');
    });
    const own = errors.filter(
      (e) => /results|webview/i.test(e) && !/service worker|iframe/i.test(e)
    );
    assert.deepEqual(own, []);
  } catch (err) {
    await shot('failure').catch(() => undefined);
    throw err;
  } finally {
    await vs.close();
  }
  console.log(`screenshots in ${SHOTS}`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
