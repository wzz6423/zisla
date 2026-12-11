#!/usr/bin/env node
// Mirrors the website's release history into a compact macOS resource so the app
// shows the same translated notes without bundling the whole site.
import fs from 'node:fs';
import { registerHooks } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const scriptDirectory = path.dirname(fileURLToPath(import.meta.url));
const repositoryRoot = path.resolve(scriptDirectory, '..', '..');
const webSource = path.join(repositoryRoot, 'web', 'src');
const outputPath = path.join(
  repositoryRoot,
  'mac',
  'Resources',
  'UpdateHistory',
  'release-notes.json',
);

const sourceURL = new URL('../../web/src/', import.meta.url);
registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier.startsWith('.') && context.parentURL?.startsWith(sourceURL.href)
      && !/\.[a-z]+$/i.test(specifier)) {
      for (const suffix of ['.ts', '/index.ts']) {
        const candidate = new URL(specifier + suffix, context.parentURL);
        if (fs.existsSync(candidate)) return nextResolve(candidate.href, context);
      }
    }
    return nextResolve(specifier, context);
  },
});

const { changelogEntries } = await import(path.join(webSource, 'content.ts'));
const { siteLocales } = await import(path.join(webSource, 'locales.ts'));
const { loadCatalog } = await import(path.join(webSource, 'i18n/index.ts'));
const catalogs = new Map(await Promise.all(siteLocales.map(async (locale) => [locale, await loadCatalog(locale)])));
const releases = changelogEntries.map((entry) => ({
  version: entry.version,
  date: entry.date,
  baseNotes: catalogs.get('en').changelog.releaseNotes[entry.version] ?? entry.notes,
  translations: Object.fromEntries(siteLocales.filter((locale) => locale !== 'en')
    .flatMap((locale) => {
      const notes = catalogs.get(locale).changelog.releaseNotes[entry.version];
      return notes ? [[locale, notes]] : [];
    })),
}));

fs.mkdirSync(path.dirname(outputPath), { recursive: true });
const output = `${JSON.stringify({ releases })}\n`;
if (process.argv.includes('--check')) {
  if (fs.readFileSync(outputPath, 'utf8') !== output) throw new Error('Update history is stale; run mac/Scripts/sync-update-history.mjs');
} else {
  fs.writeFileSync(outputPath, output);
}
console.log(`wrote ${releases.length} releases to ${path.relative(repositoryRoot, outputPath)}`);
