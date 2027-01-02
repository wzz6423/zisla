import assert from 'node:assert/strict';
import test from 'node:test';
import {
  parseRepositoryFileURL,
  validatePluginDirectory,
} from '../../Scripts/validate-plugin-directory.mjs';

const licenseText = 'Permission is hereby granted, free of charge, to any person obtaining a copy. '
  + 'The above copyright notice and this permission notice shall be included in all copies. '
  + 'THE SOFTWARE IS PROVIDED "AS IS".';
const indexURL = 'https://github.com/example/list/blob/main/plugins.json';

function entry(overrides = {}) {
  return {
    id: 'com.example.sample',
    title: 'Sample plugin',
    url: 'https://github.com/example/plugin',
    sourceURL: 'https://github.com/example/plugin/blob/main/Sources/Plugin.swift',
    license: 'MIT',
    licenseURL: 'https://github.com/example/plugin/blob/main/LICENSE',
    ...overrides,
  };
}

function catalog(official = [], thirdParty = []) {
  return { schemaVersion: 1, official, thirdParty };
}

function respond(url) {
  if (url.pathname.endsWith('/LICENSE')) return new Response(licenseText);
  return new Response('public struct Plugin {}');
}

test('normalizes readable links from GitHub, Gitee, and nested GitLab projects', async () => {
  for (const [repo, separator, raw] of [
    ['github.com/acme/plugin', '/', 'raw.githubusercontent.com/acme/plugin/'],
    ['gitee.com/acme/plugin', '/', 'gitee.com/acme/plugin/raw/'],
    ['gitlab.com/acme/tools/plugin', '/-/', 'gitlab.com/acme/tools/plugin/-/raw/'],
  ]) {
    const base = `https://${repo}${separator}`;
    const sourceURL = `${base}blob/main/folder/Plugin.swift`;
    const source = parseRepositoryFileURL(sourceURL);
    assert.equal(source.rawURL.href, `https://${raw}main/folder/Plugin.swift`);
    assert.equal(source.repository, repo);
    assert.equal(parseRepositoryFileURL(source.rawURL.href).repository, repo);
    const item = entry({ url: `${base}tree/main/folder`, sourceURL, licenseURL: `${base}blob/main/LICENSE` });
    const requested = [];
    await validatePluginDirectory(catalog([item]), {
      fetchImpl(url, options) {
        requested.push(url.href);
        assert.equal(options.redirect, 'error');
        assert.ok(options.signal instanceof AbortSignal);
        return respond(url);
      },
    });
    assert.deepEqual(requested, [item.url, source.rawURL.href, `https://${raw}main/LICENSE`]);
  }
});

test('rejects unsafe URL variants and unsupported repository paths before requesting them', async () => {
  const invalid = [
    'http://github.com/acme/plugin/blob/main/Plugin.swift',
    'https://user:pass@github.com/acme/plugin/blob/main/Plugin.swift',
    'https://example.com/acme/plugin/Plugin.swift',
    'https://example.com/acme/plugin/blob/main/Plugin.swift',
    'https://github.com/acme/plugin',
    'https://gitee.com/acme/plugin/tree/main/src',
    'https://gitlab.com/a/-/blob/main/Plugin.swift',
    'https://raw.githubusercontent.com/acme/plugin/main',
  ];
  for (const url of invalid) assert.throws(() => parseRepositoryFileURL(url));
  const base = entry().sourceURL;
  let requests = 0;
  for (const token of ['?', '#', '?query', '#part', '%2f', '%5c', '\\', '\n', '../', '%2e%2e/']) {
    for (const key of ['url', 'sourceURL', 'licenseURL']) {
      const value = base.replace('Sources/', `Sources/${token}`);
      await assert.rejects(validatePluginDirectory(catalog([entry({ [key]: value })]), {
        fetchImpl() { requests += 1; },
      }));
    }
  }
  assert.equal(requests, 0);
});

test('rejects invalid metadata, unrelated landing pages and licenses from another project or ref', async () => {
  for (const overrides of [
    { id: ' ' }, { title: ' ' }, { id: 'Bad..id' }, { url: 'https://example.com/plugin' },
    { url: 'https://github.com/example/plugin/tree/main/Other' },
    { sourceURL: 'https://example.com/Plugin.swift' },
    { sourceURL: entry().licenseURL },
    { licenseURL: 'https://github.com/acme/other/blob/main/LICENSE' },
    { licenseURL: 'https://github.com/example/plugin/blob/old/LICENSE' },
    { license: 'Proprietary' }, { license: 'toString' },
  ]) await assert.rejects(validatePluginDirectory(catalog([entry(overrides)]), { fetchImpl: respond }));
  for (const value of ['{', 'null', { ...catalog(), schemaVersion: 2 }, { ...catalog(), official: null },
    catalog([entry()], [entry()])]) {
    await assert.rejects(validatePluginDirectory(value, { fetchImpl: respond }));
  }
});

test('keeps an empty directory valid without making network requests', async () => {
  let requests = 0;
  const result = await validatePluginDirectory(catalog(), { fetchImpl() { requests += 1; } });
  assert.equal(requests, 0);
  assert.deepEqual(result.catalog, catalog());
  assert.equal(result.entries.length, 0);
});

test('expands one index into a reviewed snapshot without changing the category or input', async () => {
  const input = catalog([], [{ indexURL }]);
  const plugins = ['clock', 'notes'].map(name => entry({
    id: 'com.example.' + name,
    url: `https://github.com/example/plugin/tree/main/${name}`,
    sourceURL: `https://github.com/example/plugin/blob/main/${name}/Plugin.swift`,
  }));
  const fetchImpl = url => url.pathname.endsWith('/plugins.json') ? Response.json(plugins) : respond(url);
  const result = await validatePluginDirectory(input, { fetchImpl, sync: true });
  assert.deepEqual(input, catalog([], [{ indexURL }]));
  assert.deepEqual(result.catalog, catalog([], [{ indexURL, plugins }]));
  assert.deepEqual(result.entries, plugins);
  await validatePluginDirectory(result.catalog, { fetchImpl });
  await assert.rejects(validatePluginDirectory(catalog([], [{ indexURL, plugins: [] }]), { fetchImpl }), /snapshot/);
  await assert.rejects(validatePluginDirectory(catalog([plugins[0]], [{ indexURL, plugins }]), { fetchImpl }), /unique/);
});

test('refuses an invalid index, recursive groups and invalid entries inside the index', async () => {
  for (const body of ['{', '{}', JSON.stringify([{ indexURL }]), JSON.stringify([entry({ license: 'Closed' })])]) {
    await assert.rejects(validatePluginDirectory(catalog([{ indexURL }]), {
      sync: true, fetchImpl: () => new Response(body),
    }));
  }
  await assert.rejects(validatePluginDirectory(catalog([{ indexURL: 'https://localhost/file.json' }]), {
    sync: true, fetchImpl: () => Response.json([]),
  }));
});

test('fails on broken landing pages, blocked redirects, timeouts and missing licenses', async () => {
  for (const [suffix, reason] of [['/plugin', 404], ['/Plugin.swift', 403], ['/LICENSE', 404]]) {
    await assert.rejects(validatePluginDirectory(catalog([entry()]), {
      fetchImpl: url => url.pathname.endsWith(suffix) ? new Response(null, { status: reason }) : respond(url),
    }), new RegExp('HTTP ' + reason));
  }
  for (const failure of ['redirect blocked', 'timeout']) {
    await assert.rejects(validatePluginDirectory(catalog([entry()]), {
      fetchImpl() { throw new Error(failure); },
    }), new RegExp(failure));
  }
});

test('rejects empty, binary, truncated, oversized or login responses as source', async () => {
  for (const response of [
    new Response(null), new Response('   '), new Response('a\0b'), new Response(Uint8Array.of(0xff)),
    new Response('Login', { headers: { 'content-type': 'text/html' } }),
    new Response('<!DOCTYPE html><html>Login</html>'),
    new Response('x'.repeat(2 * 1024 * 1024 + 1)),
    new Response(new ReadableStream({ start(controller) { controller.error(new Error('interrupted')); } })),
  ]) {
    await assert.rejects(validatePluginDirectory(catalog([entry()]), {
      fetchImpl: url => url.pathname.endsWith('.swift') ? response : respond(url),
    }));
  }
});

test('a license name or a short MIT fragment alone cannot establish a matching license', async () => {
  for (const body of ['MIT', 'All rights reserved.', 'Permission is hereby granted, free of charge']) {
    await assert.rejects(validatePluginDirectory(catalog([entry()]), {
      fetchImpl: url => url.pathname.endsWith('/LICENSE') ? new Response(body) : respond(url),
    }), /declared MIT/);
  }
});

test('rejects documentation, Git LFS pointers and copies of the license in place of source', async () => {
  let requests = 0;
  await assert.rejects(validatePluginDirectory(catalog([entry({ sourceURL: entry().licenseURL })]), {
    fetchImpl(url) { requests += 1; return respond(url); },
  }), /separate source/);
  assert.equal(requests, 0);
  const readme = entry({ sourceURL: entry().sourceURL.replace('Plugin.swift', 'README.md') });
  await assert.rejects(validatePluginDirectory(catalog([readme]), { fetchImpl: respond }));
  for (const text of [licenseText, 'version https://git-lfs.github.com/spec/v1\noid sha256:example']) {
    await assert.rejects(validatePluginDirectory(catalog([entry()]), {
      fetchImpl: url => url.pathname.endsWith('.swift') ? new Response(text) : respond(url),
    }), /source/);
  }
});

test('bounds the expanded catalog before checking individual plugin pages', async () => {
  const oversized = '[ ' + ' '.repeat(1024 * 1024) + ']';
  let requests = 0;
  await assert.rejects(validatePluginDirectory(catalog([{ indexURL }]), {
    sync: true,
    fetchImpl() { requests += 1; return new Response(oversized); },
  }), /size limit/);
  const direct = entry({ title: 'x'.repeat(1024 * 1024 - 300) });
  await assert.rejects(validatePluginDirectory(catalog([direct, { indexURL }]), {
    sync: true,
    fetchImpl() { requests += 1; return Response.json([entry({ id: 'second' })]); },
  }), /size limit/);
  assert.equal(requests, 2);
});

test('normalizes complete Git refs without equating distinct revisions or allowing unsupported refs', async () => {
  const headSource = 'https://raw.githubusercontent.com/example/plugin/refs/heads/main/Sources/Plugin.swift';
  const headParsed = parseRepositoryFileURL(headSource);
  assert.equal(headParsed.ref, 'main');
  assert.equal(headParsed.refKind, 'heads');
  assert.equal(headParsed.rawURL.href, headSource);
  assert.equal(headParsed.treeURL, 'https://github.com/example/plugin/tree/main/Sources/Plugin.swift');

  await validatePluginDirectory(catalog([entry({
    sourceURL: headSource,
    licenseURL: 'https://github.com/example/plugin/blob/main/LICENSE',
  })]), { fetchImpl: respond });

  await validatePluginDirectory(catalog([entry({
    sourceURL: 'https://raw.githubusercontent.com/example/plugin/refs/tags/v1.0/Sources/Plugin.swift',
    licenseURL: 'https://github.com/example/plugin/blob/v1.0/LICENSE',
  })]), { fetchImpl: respond });

  await assert.rejects(validatePluginDirectory(catalog([entry({
    sourceURL: headSource,
    licenseURL: 'https://raw.githubusercontent.com/example/plugin/refs/tags/main/LICENSE',
  })]), { fetchImpl: respond }), /same repository and revision/);

  await assert.rejects(validatePluginDirectory(catalog([entry({
    sourceURL: 'https://raw.githubusercontent.com/example/plugin/refs/heads/main/LICENSE',
    licenseURL: 'https://github.com/example/plugin/blob/main/LICENSE',
  })]), { fetchImpl: respond }), /separate source/);

  assert.throws(() => parseRepositoryFileURL('https://raw.githubusercontent.com/example/plugin/refs/pull/1/head/Plugin.swift'));
  assert.throws(() => parseRepositoryFileURL('https://raw.githubusercontent.com/example/plugin/refs/heads/main'));
});

test('rejects malformed entries without echoing the input or reaching the network', async () => {
  let seed = 17;
  let requests = 0;
  for (let i = 0; i < 32; i += 1) {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    const field = Object.keys(entry())[seed % 6];
    const value = [null, false, 42, ['fixture-secret'], { key: 'fixture-secret' }][(seed >>> 8) % 5];
    await assert.rejects(validatePluginDirectory(catalog([entry({ [field]: value })]), {
      fetchImpl() { requests += 1; },
    }), error => !error.message.includes('fixture-secret'));
  }
  assert.equal(requests, 0);
});

test('accepts optional marketplace metadata while remaining compatible with minimal entries', async () => {
  const rich = entry({
    id: 'com.example.rich',
    summary: 'Displays live build status directly in the island.',
    category: 'developer',
    tags: ['CI', 'Build', 'Status'],
    capabilities: ['live-activity', 'status-card'],
  });
  const minimal = entry({ id: 'com.example.minimal' });
  const result = await validatePluginDirectory(catalog([minimal], [rich]), { fetchImpl: respond });
  assert.equal(result.entries.length, 2);
});

test('rejects invalid optional marketplace metadata without echoing untrusted values', async () => {
  const invalidCases = [
    { summary: '' },
    { summary: 'x'.repeat(301) },
    { summary: 'bad\u0000summary' },
    { summary: 'spoof\u202Esummary' },
    { summary: 123 },
    { category: 'unknown-category' },
    { category: 42 },
    { tags: 'not-an-array' },
    { tags: [''] },
    { tags: ['dup', 'DUP'] },
    { tags: ['x'.repeat(33)] },
    { tags: Array.from({ length: 13 }, (_, idx) => `tag-${idx}`) },
    { tags: ['bad\ntag'] },
    { capabilities: 'live-activity' },
    { capabilities: ['BadCap'] },
    { capabilities: ['dup', 'dup'] },
    { capabilities: ['../escape'] },
    { capabilities: Array.from({ length: 17 }, (_, idx) => `cap-${idx}`) },
    { capabilities: ['fixture-secret!'] },
  ];
  let requests = 0;
  for (const overrides of invalidCases) {
    await assert.rejects(
      validatePluginDirectory(catalog([entry(overrides)]), {
        fetchImpl() { requests += 1; },
      }),
      error => !error.message.includes('fixture-secret'),
    );
  }
  assert.equal(requests, 0);
});
