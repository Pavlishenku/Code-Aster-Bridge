/**
 * Drives a real VS Code (downloaded by @vscode/test-electron) with this extension loaded in
 * development mode, through Playwright. Playwright is not a dependency of the extension:
 * it is taken from the machine (`npm install --no-save playwright` otherwise).
 */
const fs = require('fs');
const os = require('os');
const path = require('path');
const { downloadAndUnzipVSCode } = require('@vscode/test-electron');
const { _electron: electron } = require('playwright');

const ROOT = path.resolve(__dirname, '../..');

const SETTINGS = {
  // file dialogs as quick inputs, which a test can fill
  'files.simpleDialog.enable': true,
  'telemetry.telemetryLevel': 'off',
  'update.mode': 'none',
  'extensions.autoCheckUpdates': false,
  'workbench.startupEditor': 'none',
  'workbench.tips.enabled': false,
  'workbench.secondarySideBar.defaultVisibility': 'hidden',
  'chat.disableAIFeatures': true,
  'security.workspace.trust.enabled': false,
  'window.menuBarVisibility': 'compact',
};

/** Starts VS Code on a copy of the given files; resolves to the window and its folder. */
async function openVsCode(files) {
  const base = fs.mkdtempSync(path.join(os.tmpdir(), 'aster-e2e-'));
  const folder = path.join(base, 'study');
  const user = path.join(base, 'user');
  fs.mkdirSync(folder);
  fs.mkdirSync(path.join(user, 'User'), { recursive: true });
  fs.writeFileSync(path.join(user, 'User', 'settings.json'), JSON.stringify(SETTINGS));
  files.forEach((f) => fs.copyFileSync(f, path.join(folder, path.basename(f))));
  const executablePath = await downloadAndUnzipVSCode({
    cachePath: path.join(ROOT, '.vscode-test'),
  });
  const args = [
    folder,
    `--extensionDevelopmentPath=${ROOT}`,
    `--user-data-dir=${user}`,
    `--extensions-dir=${path.join(base, 'extensions')}`,
    '--disable-gpu',
    '--disable-updates',
    '--skip-welcome',
    '--skip-release-notes',
    '--disable-workspace-trust',
  ];
  if (process.platform === 'linux' && process.getuid() === 0) {
    args.push('--no-sandbox'); // Chromium refuses its sandbox to root
  }
  const env = { ...process.env, VS_CODE_ASTER_DISABLE_LSP: '1' };
  delete env.ELECTRON_RUN_AS_NODE;
  const app = await electron.launch({ executablePath, args, env, timeout: 60000 });
  const page = await app.firstWindow();
  await page.setViewportSize({ width: 1500, height: 950 }).catch(() => undefined);
  await page.waitForSelector('.monaco-workbench', { timeout: 60000 });
  return {
    app,
    page,
    folder,
    async close() {
      await app.close();
      fs.rmSync(base, { recursive: true, force: true });
    },
  };
}

/** Runs a command of the palette by its title. */
async function runCommand(page, title) {
  await page.keyboard.press('F1');
  const input = page.locator('.quick-input-widget input').first();
  await input.waitFor({ state: 'visible' });
  await input.fill(`>${title}`);
  await page.locator('.quick-input-list .monaco-list-row', { hasText: title }).first().click();
}

module.exports = { ROOT, openVsCode, runCommand };
