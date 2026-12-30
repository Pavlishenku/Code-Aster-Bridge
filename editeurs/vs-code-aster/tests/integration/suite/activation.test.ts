import * as assert from 'assert';
import * as vscode from 'vscode';

const EXTENSION_ID = 'anas-hafid.code-aster-bridge';

const CONTRIBUTED_COMMANDS = [
  'code-aster-bridge.generateStudy',
  'code-aster-bridge.run-aster',
  'code-aster-bridge.exportDoc',
  'code-aster-bridge.meshViewer',
  'code-aster-bridge.restartLSPServer',
  'code-aster-bridge.showCatalogInfo',
];

describe('extension activation', () => {
  it('activates (LSP gated off) and exposes a test handle', async () => {
    const ext = vscode.extensions.getExtension(EXTENSION_ID);
    assert.ok(ext, `extension ${EXTENSION_ID} should be found`);
    const api = await ext!.activate();
    assert.ok(
      api && (api as { lspServer?: unknown }).lspServer,
      'activate() returns lspServer handle'
    );
  });

  it('registers all contributed commands', async () => {
    const ext = vscode.extensions.getExtension(EXTENSION_ID)!;
    await ext.activate();
    const commands = await vscode.commands.getCommands(true);
    for (const id of CONTRIBUTED_COMMANDS) {
      assert.ok(commands.includes(id), `command should be registered: ${id}`);
    }
  });
});
