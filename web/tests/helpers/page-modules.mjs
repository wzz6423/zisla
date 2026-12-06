import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import vm from 'node:vm';

const pageModules = ['markup.ts', 'changelog.ts', 'homePage.ts', 'helpPage.ts', 'heroScene.ts'];

const stripImportsAndExports = (source) => source
  .replace(/^import\s+[\s\S]*?from\s+['"][^'"]+['"];\s*/gm, '')
  .replace(/^import\s+['"][^'"]+['"];\s*/gm, '')
  .replace(/^export\s+/gm, '');

export const registerPageModules = (context, sourceRoot) => {
  for (const module of pageModules) {
    const source = stripImportsAndExports(
      stripTypeScriptTypes(readFileSync(new URL(module, sourceRoot), 'utf8')),
    );
    vm.runInContext(source, context);
  }
};
