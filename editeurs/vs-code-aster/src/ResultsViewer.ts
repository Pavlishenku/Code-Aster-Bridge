/**
 * Results viewer of bar and plate structures: displays the result fields of a MED file
 * (deformed shape, beam diagrams, plate isovalues, reactions, envelopes, evolution over
 * the steps) inside VS Code, without ParaVis. The MED file is read in the worker thread
 * (src/med/medWorker.ts); the drawing is done by the webview (webviews/results).
 */
import * as vscode from 'vscode';
import * as fs from 'fs';
import * as path from 'path';
import { readResultsCases, readResultsCatalog } from './med/medClient';
import type { CaseRequest } from './med/resultsTypes';

/** What the webview posts (webviews/results/src/host.ts). */
interface ViewerMessage {
  type: 'ready' | 'cases' | 'save' | 'copy' | 'combinations';
  id?: number;
  cases?: CaseRequest[];
  sub?: string;
  /** save: proposed file name and content (text, or base64 for an image) */
  name?: string;
  text?: string;
  base64?: string;
  /** named combinations of the file, kept in the workspace state */
  combinations?: unknown[];
}

export class ResultsViewer {
  public static readonly viewType = 'code-aster-bridge.resultsViewer';
  private static open = new Map<string, ResultsViewer>();

  /** Opens (or reveals) the viewer of a MED file. */
  public static show(extensionRoot: string, file: string, memento?: vscode.Memento): void {
    const existing = ResultsViewer.open.get(file);
    if (existing) {
      existing.panel.reveal();
      void existing.sendCatalog();
      return;
    }
    ResultsViewer.open.set(file, new ResultsViewer(extensionRoot, file, memento));
  }

  private readonly panel: vscode.WebviewPanel;

  private constructor(
    private readonly extensionRoot: string,
    private readonly file: string,
    private readonly memento?: vscode.Memento
  ) {
    const htmlDir = path.join(extensionRoot, 'webviews', 'results', 'dist');
    this.panel = vscode.window.createWebviewPanel(
      ResultsViewer.viewType,
      `Results: ${path.basename(file)}`,
      vscode.ViewColumn.Active,
      {
        enableScripts: true,
        retainContextWhenHidden: true,
        localResourceRoots: [vscode.Uri.file(htmlDir)],
      }
    );
    const icon = vscode.Uri.file(path.join(extensionRoot, 'media', 'images', 'icone-eye.svg'));
    this.panel.iconPath = { light: icon, dark: icon };
    this.panel.webview.html = this.html(htmlDir);
    this.panel.onDidDispose(() => ResultsViewer.open.delete(file));
    this.panel.webview.onDidReceiveMessage((msg) => void this.onMessage(msg));
  }

  private html(dir: string): string {
    const webview = this.panel.webview;
    let html = fs.readFileSync(path.join(dir, 'index.html'), 'utf8');
    html = html.replace(/(<link[^>]+?href="|<script[^>]+?src=")([^"]+?)"/g, (_m, p1, p2) => {
      const uri = webview.asWebviewUri(vscode.Uri.file(path.join(dir, p2)));
      return `${p1}${uri.toString()}"`;
    });
    return html.replace(/\${webview.cspSource}/g, webview.cspSource);
  }

  private async sendCatalog(): Promise<void> {
    try {
      const catalog = await readResultsCatalog(this.file);
      const combinations = this.memento?.get(this.combinationsKey) ?? [];
      void this.panel.webview.postMessage({ type: 'catalog', catalog, combinations });
    } catch (err) {
      this.fail(err);
    }
  }

  private get combinationsKey(): string {
    return `resultsViewer.combinations:${this.file}`;
  }

  private fail(err: unknown, id?: number): void {
    const message = err instanceof Error ? err.message : String(err);
    void this.panel.webview.postMessage({ type: 'error', id, message });
  }

  private async onMessage(msg: ViewerMessage): Promise<void> {
    try {
      if (msg.type === 'ready') {
        await this.sendCatalog();
      } else if (msg.type === 'cases' && msg.cases) {
        const data = await readResultsCases(this.file, msg.cases, msg.sub);
        void this.panel.webview.postMessage({ type: 'cases', id: msg.id, data });
      } else if (msg.type === 'save' && msg.name) {
        await this.save(msg.name, msg.text, msg.base64);
      } else if (msg.type === 'copy' && msg.text !== undefined) {
        await vscode.env.clipboard.writeText(msg.text);
        void vscode.window.setStatusBarMessage('Profile copied to the clipboard', 3000);
      } else if (msg.type === 'combinations') {
        await this.memento?.update(this.combinationsKey, msg.combinations);
      }
    } catch (err) {
      this.fail(err, msg.id);
    }
  }

  /** Writes an exported file where the user chooses, next to the MED file by default. */
  private async save(name: string, text?: string, base64?: string): Promise<void> {
    const target = await vscode.window.showSaveDialog({
      defaultUri: vscode.Uri.file(path.join(path.dirname(this.file), name)),
    });
    if (!target) {
      return;
    }
    const data = base64 === undefined ? Buffer.from(text ?? '') : Buffer.from(base64, 'base64');
    await vscode.workspace.fs.writeFile(target, data);
    void vscode.window.setStatusBarMessage(`Saved ${path.basename(target.fsPath)}`, 5000);
  }
}

/** The MED file a command applies to: the explorer selection, else the active editor or tab. */
export function targetMedFile(uri?: vscode.Uri): string | undefined {
  if (uri?.fsPath) {
    return uri.fsPath;
  }
  const doc = vscode.window.activeTextEditor?.document.uri;
  if (doc) {
    return doc.fsPath;
  }
  const input = vscode.window.tabGroups.activeTabGroup.activeTab?.input as
    { uri?: vscode.Uri } | undefined;
  return input?.uri?.fsPath;
}
