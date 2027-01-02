import { readFile } from 'node:fs/promises';
import { isDeepStrictEqual } from 'node:util';
import { pathToFileURL } from 'node:url';

const MAX_CATALOG_BYTES = 1024 * 1024;
const MAX_REMOTE_BYTES = 2 * 1024 * 1024;
const SUPPORTED_CATEGORIES = new Set(['ai', 'productivity', 'developer', 'media', 'system', 'utilities']);
const MAX_SUMMARY_LENGTH = 300;
const MAX_TAG_COUNT = 12;
const MAX_TAG_LENGTH = 32;
const MAX_CAPABILITY_COUNT = 16;
const licenseEvidence = {
  '0BSD': [/permission to use, copy, modify, and\/or distribute this software/],
  'Apache-2.0': [/apache license/, /version 2\.0/],
  'BSD-2-Clause': [/redistribution and use in source and binary forms/, /this list of conditions/],
  'BSD-3-Clause': [/redistribution and use in source and binary forms/, /neither the name/],
  'CC0-1.0': [/creative commons legal code/, /cc0 1\.0/],
  'GPL-2.0-only': [/gnu general public license/, /version 2/],
  'GPL-2.0-or-later': [/gnu general public license/, /version 2/],
  'GPL-3.0-only': [/gnu general public license/, /version 3/],
  'GPL-3.0-or-later': [/gnu general public license/, /version 3/],
  ISC: [/isc license|permission to use, copy, modify, and\/or distribute this software/],
  'LGPL-2.1-only': [/gnu lesser general public license/, /version 2\.1/],
  'LGPL-2.1-or-later': [/gnu lesser general public license/, /version 2\.1/],
  MIT: [/permission is hereby granted, free of charge/, /this permission notice/, /the software is provided "as is"/],
  'MPL-2.0': [/mozilla public license/, /2\.0/],
  Unlicense: [/this is free and unencumbered software released into the public domain/],
};

function publicURL(value, label) {
  // Reject ambiguous paths before URL normalization can hide traversal or delimiters.
  if (typeof value !== 'string' || !/^https:\/\/[a-z.]+\//.test(value)
      || /[\s\\?#]|%2[ef]|%5c|\/\.{1,2}(\/|$)/i.test(value)) {
    throw new Error(`${label} must be a public HTTPS URL without credentials, query, or fragment.`);
  }
  return new URL(value);
}

export function parseRepositoryFileURL(value, label = 'Source URL') {
  const url = publicURL(value, label);
  const parts = url.pathname.slice(1).split('/');
  const gitlab = url.hostname === 'gitlab.com';
  const githubRaw = url.hostname === 'raw.githubusercontent.com';
  const end = gitlab ? parts.indexOf('-') : 2;
  const marker = end + (gitlab ? 1 : 0);
  const file = parts.slice(githubRaw ? end : marker + 1);
  const modes = url.hostname === 'github.com' ? ['blob'] : ['blob', 'raw'];
  if (!['github.com', 'gitee.com', 'gitlab.com', 'raw.githubusercontent.com'].includes(url.hostname)
      || end < 2 || parts.includes('') || file.length < 2 || (!githubRaw && !modes.includes(parts[marker]))) {
    throw new Error(`${label} must point to a GitHub, Gitee, or GitLab file.`);
  }
  const repo = parts.slice(0, end).join('/');
  const provider = githubRaw ? 'github.com' : url.hostname;
  const repository = `${provider}/${repo}`;
  const prefix = `https://${repository}/${gitlab ? '-/' : ''}`;
  const raw = provider === 'github.com' ? `https://raw.githubusercontent.com/${repo}/` : prefix + 'raw/';
  let refKind = 'short';
  let ref = file[0];
  let filePath = file.slice(1);
  if (file[0] === 'refs') {
    if (!['heads', 'tags'].includes(file[1]) || file.length < 4) {
      throw new Error(`${label} uses an unsupported Git ref form.`);
    }
    refKind = file[1];
    ref = file[2];
    filePath = file.slice(3);
  }
  return {
    repository,
    refKind,
    ref,
    filePath: filePath.join('/'),
    rawURL: new URL(raw + file.join('/')),
    treeURL: `${prefix}tree/${ref}/${filePath.join('/')}`,
  };
}

async function request(url, label, fetchImpl, page = false) {
  const response = await fetchImpl(url, { redirect: 'error', signal: AbortSignal.timeout(15_000) });
  if (page || !response.ok) {
    await response.body?.cancel();
    if (!response.ok) throw new Error(`${label} returned HTTP ${response.status}.`);
    return;
  }
  const chunks = [];
  let size = 0;
  if (response.body) {
    for await (const chunk of response.body) {
      size += chunk.byteLength;
      if (size > MAX_REMOTE_BYTES) throw new Error(`${label} exceeds the file size limit.`);
      chunks.push(chunk);
    }
  }
  const text = new TextDecoder('utf-8', { fatal: true }).decode(Buffer.concat(chunks)).trim();
  if (!text || text.includes('\0') || /^text\/html/i.test(response.headers.get('content-type'))
      || /^<(?:!doctype html|html\b)/i.test(text)) {
    throw new Error(`${label} must contain readable, non-empty text.`);
  }
  return text;
}

function validateEntry(entry, ids) {
  if (typeof entry?.id !== 'string' || !/^[a-z0-9]+(?:[.-][a-z0-9]+)*$/.test(entry.id)
      || ids.has(entry.id) || typeof entry.title !== 'string' || !entry.title.trim()
      || 'indexURL' in entry || 'plugins' in entry) {
    throw new Error('Each plugin must have a unique stable id and a non-empty title.');
  }
  ids.add(entry.id);
  if (typeof entry.license !== 'string' || !Object.hasOwn(licenseEvidence, entry.license)) {
    throw new Error(`Plugin ${entry.id} must declare a supported SPDX open-source license.`);
  }
  const page = publicURL(entry.url, entry.id);
  const source = parseRepositoryFileURL(entry.sourceURL, `${entry.id} source`);
  const license = parseRepositoryFileURL(entry.licenseURL, `${entry.id} license`);
  const root = `https://${source.repository}`;
  const landing = page.href.replace(/\/$/, '');
  if (landing !== root && !(landing.startsWith(root + '/') && source.treeURL.startsWith(landing + '/'))) {
    throw new Error(`${entry.id} must link to its source repository or a containing directory.`);
  }
  const sameRef = source.ref === license.ref
    && (source.refKind === license.refKind || source.refKind === 'short' || license.refKind === 'short');
  if (source.repository !== license.repository || !sameRef
      || source.filePath === license.filePath || /\.(md|txt|rst)$/i.test(source.rawURL.pathname)) {
    throw new Error(`${entry.id} requires separate source and license files in the same repository and revision.`);
  }
  validateOptionalMetadata(entry);
  return { entry, page, source, license };
}

function hasUnsafeControlChars(value) {
  return /[\u0000-\u001f\u007f-\u009f\u202a-\u202e\u2066-\u2069]/.test(value);
}

function validateOptionalMetadata(entry) {
  if ('summary' in entry && entry.summary !== null) {
    if (typeof entry.summary !== 'string' || !entry.summary.trim()
        || entry.summary.length > MAX_SUMMARY_LENGTH || hasUnsafeControlChars(entry.summary)) {
      throw new Error(`Plugin ${entry.id} has an invalid summary.`);
    }
  }
  if ('category' in entry && entry.category !== null) {
    if (typeof entry.category !== 'string' || !SUPPORTED_CATEGORIES.has(entry.category)) {
      throw new Error(`Plugin ${entry.id} has an unsupported category.`);
    }
  }
  if ('tags' in entry && entry.tags !== null) {
    if (!Array.isArray(entry.tags) || entry.tags.length > MAX_TAG_COUNT) {
      throw new Error(`Plugin ${entry.id} has invalid tags.`);
    }
    const seen = new Set();
    for (const tag of entry.tags) {
      if (typeof tag !== 'string' || !tag.trim() || tag.length > MAX_TAG_LENGTH
          || hasUnsafeControlChars(tag) || /[\r\n]/.test(tag)) {
        throw new Error(`Plugin ${entry.id} has an invalid tag.`);
      }
      const key = tag.trim().toLowerCase();
      if (seen.has(key)) throw new Error(`Plugin ${entry.id} has duplicate tags.`);
      seen.add(key);
    }
  }
  if ('capabilities' in entry && entry.capabilities !== null) {
    if (!Array.isArray(entry.capabilities) || entry.capabilities.length > MAX_CAPABILITY_COUNT) {
      throw new Error(`Plugin ${entry.id} has invalid capabilities.`);
    }
    const seen = new Set();
    for (const capability of entry.capabilities) {
      if (typeof capability !== 'string' || !/^[a-z][a-z0-9._-]{0,63}$/.test(capability)) {
        throw new Error(`Plugin ${entry.id} has an invalid capability.`);
      }
      if (seen.has(capability)) throw new Error(`Plugin ${entry.id} has duplicate capabilities.`);
      seen.add(capability);
    }
  }
}

export async function validatePluginDirectory(input, { fetchImpl = fetch, sync = false } = {}) {
  const catalog = typeof input === 'string' ? JSON.parse(input) : structuredClone(input);
  if (catalog?.schemaVersion !== 1 || !Array.isArray(catalog.official) || !Array.isArray(catalog.thirdParty)) {
    throw new Error('PluginDirectory.json must use schemaVersion 1 with official and thirdParty arrays.');
  }
  const entries = [];
  let indexBytes = 0;
  for (const item of [...catalog.official, ...catalog.thirdParty]) {
    if (!item || typeof item !== 'object' || !('indexURL' in item)) {
      entries.push(item);
      continue;
    }
    const index = parseRepositoryFileURL(item.indexURL, 'Plugin index');
    const body = await request(index.rawURL, 'Plugin index', fetchImpl);
    indexBytes += Buffer.byteLength(body);
    if (indexBytes > MAX_CATALOG_BYTES) throw new Error('Plugin indexes exceed the catalog size limit.');
    const plugins = JSON.parse(body);
    if (!Array.isArray(plugins) || Object.keys(item).some(key => !['indexURL', 'plugins'].includes(key))) {
      throw new Error('An index must contain a flat JSON array of plugins.');
    }
    if (!sync && !isDeepStrictEqual(item.plugins, plugins)) {
      throw new Error(`Update the reviewed snapshot of ${item.indexURL} with --sync.`);
    }
    item.plugins = plugins;
    for (const plugin of plugins) entries.push(plugin);
  }
  if (sync && Buffer.byteLength(JSON.stringify(catalog, null, 2) + '\n') > MAX_CATALOG_BYTES) {
    throw new Error('The expanded plugin directory exceeds the size limit.');
  }
  const ids = new Set();
  const checks = entries.map(entry => validateEntry(entry, ids));
  for (const { entry, page, source, license } of checks) {
    await request(page, `${entry.id} page`, fetchImpl, true);
    const code = await request(source.rawURL, `${entry.id} source`, fetchImpl);
    const text = await request(license.rawURL, `${entry.id} license`, fetchImpl);
    if (code === text || code.startsWith('version https://git-lfs.github.com/spec/')) {
      throw new Error(`${entry.id} must link to actual source text.`);
    }
    const normalized = text.toLowerCase().replace(/\s+/g, ' ');
    if (!licenseEvidence[entry.license].every(pattern => pattern.test(normalized))) {
      throw new Error(`${entry.id} licenseURL does not contain the declared ${entry.license} license text.`);
    }
  }
  return { catalog, entries };
}

async function main() {
  const filename = process.argv[2] ?? new URL('../Resources/PluginDirectory.json', import.meta.url);
  const source = await readFile(filename);
  if (source.byteLength > MAX_CATALOG_BYTES) throw new Error('PluginDirectory.json exceeds the size limit.');
  const sync = process.argv[3] === '--sync';
  const { catalog, entries } = await validatePluginDirectory(new TextDecoder('utf-8', { fatal: true }).decode(source), { sync });
  console.log(sync ? JSON.stringify(catalog, null, 2) : `Plugin directory valid: ${entries.length} entries checked.`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
