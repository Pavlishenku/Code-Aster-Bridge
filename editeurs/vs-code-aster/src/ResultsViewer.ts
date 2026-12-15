/**
 * Results viewer of bar and plate structures: displays the result fields of a MED file
 * (deformed shape, beam diagrams, plate isovalues, reactions, envelopes, evolution over
 * the steps) inside VS Code, without ParaVis. The MED file is read in the worker thread
 * (src/med/medWorker.ts); the drawing is done by the webview (webviews/results).
 */
import * as vscode from 'vscode';
import * as fs from 'fs';
import * as path from 'path';
import { readResultsCatalog, readResultsSeries } from './med/medClient';

export class ResultsViewer {
  public static readonly viewType = 'vs-code-aster.resultsViewer';
  private static open = new Map<string, ResultsViewer>();

  /** Opens (or reveals) the viewer of a MED file. */
  public static show(extensionRoot: string, file: string): void {
    const existing = ResultsViewer.open.get(file);
    if (existing) {
      existing.panel.reveal();
      void existing.sendCatalog();
      return;
    }
    ResultsViewer.open.set(file, new ResultsViewer(extensionRoot, file));
  }

  private readonly panel: vscode.WebviewPanel;

  private constructor(
    private readonly extensionRoot: string,
    private readonly file: string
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
      void this.panel.webview.postMessage({ type: 'catalog', catalog });
    } catch (err) {
      this.fail(err);
    }
  }

  private fail(err: unknown, id?: number): void {
    const message = err instanceof Error ? err.message : String(err);
    void this.panel.webview.postMessage({ type: 'error', id, message });
  }

  private async onMessage(msg: { type: string; id?: number; field?: string; steps?: string[] }) {
    if (msg.type === 'ready') {
      await this.sendCatalog();
    } else if (msg.type === 'series' && msg.field && msg.steps) {
      try {
        const data = await readResultsSeries(this.file, msg.field, msg.steps);
        void this.panel.webview.postMessage({ type: 'series', id: msg.id, data });
      } catch (err) {
        this.fail(err, msg.id);
      }
    }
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
