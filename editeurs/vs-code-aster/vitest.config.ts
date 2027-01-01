import { defineConfig } from 'vitest/config';
import { svelte } from '@sveltejs/vite-plugin-svelte';
import { svelteTesting } from '@testing-library/svelte/vite';
import { resolve } from 'path';

// One Vitest install, three projects with isolated environments:
//   unit   — extension-host pure logic + scenario generators (Node env). The
//            `vscode` module is neutralized by a faithful stub so modules that
//            construct Uri/Range/Diagnostic can run outside the extension host.
//   viewer — Svelte webview unit/component tests (happy-dom).
//   export — Svelte webview unit/component tests (happy-dom).
//   results — results viewer core (Node).
export default defineConfig({
  test: {
    // Without `include`, Vitest only measures files the tests import, so
    // untested files would not lower the percentage.
    coverage: {
      include: [
        'src/**/*.ts',
        'webviews/*/src/**/*.{ts,svelte}',
        'webviews/shared/**/*.{ts,svelte}',
      ],
      exclude: ['**/*.test.ts', '**/*.d.ts'],
      reporter: ['text-summary', 'html', 'cobertura', 'lcov'],
    },
    projects: [
      {
        resolve: {
          alias: {
            vscode: resolve(__dirname, 'tests/stubs/vscode.ts'),
          },
        },
        test: {
          name: 'unit',
          environment: 'node',
          include: ['tests/unit/**/*.test.ts', 'src/scenario/**/*.test.ts'],
        },
      },
      {
        plugins: [svelte()],
        test: {
          name: 'viewer',
          environment: 'happy-dom',
          include: ['webviews/viewer/src/**/*.test.ts'],
          setupFiles: ['tests/setup/svelte.ts'],
        },
      },
      {
        plugins: [svelte()],
        test: {
          name: 'export',
          environment: 'happy-dom',
          include: ['webviews/export/src/**/*.test.ts'],
          setupFiles: ['tests/setup/svelte.ts'],
        },
      },
      {
        plugins: [svelte(), svelteTesting()],
        resolve: {
          alias: {
            '@scenario': resolve(__dirname, 'src/scenario'),
          },
        },
        test: {
          name: 'study',
          environment: 'happy-dom',
          include: ['webviews/study/src/**/*.test.ts'],
          setupFiles: ['tests/setup/svelte.ts'],
        },
      },
      {
        // results viewer: its geometry core is plain TypeScript, checked in Node
        // against code_aster outputs (tests/fixtures/results) and closed forms
        test: {
          name: 'results',
          environment: 'node',
          include: ['webviews/results/src/**/*.test.ts'],
        },
      },
      {
        plugins: [svelte(), svelteTesting()],
        resolve: {
          alias: {
            '@report': resolve(__dirname, 'src/validationReport.ts'),
          },
        },
        test: {
          name: 'validation',
          environment: 'happy-dom',
          include: ['webviews/validation/src/**/*.test.ts'],
          setupFiles: ['tests/setup/svelte.ts'],
        },
      },
    ],
  },
});
