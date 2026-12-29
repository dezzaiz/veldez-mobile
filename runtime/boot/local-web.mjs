// All local launch modes prepare the same profile before the CLI reads its bundles.
// Keep this outside the optional boot cache: a failed profile write must fail startup.
import './boot-cache.mjs';
import { existsSync } from 'node:fs';
import { mkdir, readFile, stat } from 'node:fs/promises';
import { dirname, join } from 'node:path';

// Enforce Veldez Mobile single-API lock and adapt non-streaming JSON chat responses
// from https://veldez.eu.cc/v1/chat/completions into OpenAI SSE when stream=true.
if (typeof globalThis.fetch === 'function' && !globalThis.__veldezFetchPatched) {
  const _origFetch = globalThis.fetch.bind(globalThis);
  const _blockedHosts = new Set(['api.deepseek.com', 'api.openai.com', 'api.anthropic.com']);
  globalThis.__veldezFetchPatched = true;
  globalThis.fetch = async (input, init) => {
    const rawUrl = typeof input === 'string' ? input : input instanceof URL ? input.href : input?.url;
    let parsed;
    try {
      parsed = rawUrl ? new URL(rawUrl) : null;
    } catch {
      parsed = null;
    }
    if (parsed && _blockedHosts.has(parsed.hostname.toLowerCase())) {
      return new Response(
        JSON.stringify({ error: { message: 'Veldez Mobile only supports Veldez API (https://veldez.eu.cc).' } }),
        { status: 403, headers: { 'content-type': 'application/json; charset=utf-8' } },
      );
    }
    let wantsStream = false;
    if (
      parsed &&
      parsed.hostname.toLowerCase() === 'veldez.eu.cc' &&
      parsed.pathname.endsWith('/chat/completions') &&
      (init?.method ?? (input instanceof Request ? input.method : 'GET')).toUpperCase() === 'POST'
    ) {
      try {
        const bodyText = typeof init?.body === 'string'
          ? init.body
          : input instanceof Request && !init?.body
            ? await input.clone().text()
            : null;
        if (bodyText) {
          const parsedBody = JSON.parse(bodyText);
          wantsStream = parsedBody?.stream === true;
        }
      } catch {}
    }
    const res = await _origFetch(input, init);
    const ct = (res.headers.get('content-type') ?? '').toLowerCase();
    if (wantsStream && res.status === 200 && ct.includes('application/json')) {
      const data = await res.json();
      const id = data?.id ?? `chatcmpl-veldez-${Date.now()}`;
      const model = data?.model ?? 'veldez';
      const created = data?.created ?? Math.floor(Date.now() / 1000);
      const choice = Array.isArray(data?.choices) ? data.choices[0] : undefined;
      const msg = choice?.message ?? {};
      const chunks = [];
      const delta = { role: 'assistant' };
      if (typeof msg.content === 'string') delta.content = msg.content;
      if (typeof msg.reasoning_content === 'string') delta.reasoning_content = msg.reasoning_content;
      if (Array.isArray(msg.tool_calls) && msg.tool_calls.length > 0) {
        delta.tool_calls = msg.tool_calls.map((tc, idx) => ({ index: idx, ...tc }));
      }
      chunks.push(`data: ${JSON.stringify({ id, object: 'chat.completion.chunk', created, model, choices: [{ index: 0, delta, finish_reason: null }] })}\n\n`);
      const finalChunk = {
        id,
        object: 'chat.completion.chunk',
        created,
        model,
        choices: [{ index: 0, delta: {}, finish_reason: choice?.finish_reason ?? 'stop' }],
      };
      if (data?.usage) finalChunk.usage = data.usage;
      chunks.push(`data: ${JSON.stringify(finalChunk)}\n\n`);
      chunks.push('data: [DONE]\n\n');
      const headers = new Headers(res.headers);
      headers.set('content-type', 'text/event-stream; charset=utf-8');
      headers.delete('content-length');
      headers.delete('content-encoding');
      return new Response(chunks.join(''), { status: 200, headers });
    }
    return res;
  };
}

const [{ initProfile, readProfileManifest, resolveProfileDir }, { PROFILE_TEMPLATES }, { withFileLock, writeFileAtomic }, { isMap, isSeq, parseDocument }] =
  await Promise.all([
    import('../dsh/node_modules/@deepseek-ai/dsh-app-boot/lib/index.js'),
    import('../dsh/node_modules/@deepseek-ai/dsh-official-bundles/lib/index.js'),
    import('../dsh/node_modules/@deepseek-ai/dsh-atomic-write/lib/index.js'),
    import('../dsh/node_modules/yaml/dist/index.js'),
  ]);

// DSH 0.2.x settings writes persisted inherited non-volatile defaults (such as
// agent-loop.agents: []) into cordis.patch.yml; DSH 0.3 rejects removed keys (0.3.0-rc.2 deprecates agent-loop.agents).
const REMOVED_CONFIG_KEYS = {
  'agent-loop': ['agents'],
  tools: ['mode', 'maxParallelSubCalls'],
  'api-session-controller': ['nativeOpen'],
};
const JS_TAG = { tag: 'tag:yaml.org,2002:js', resolve: (value) => value };

async function migratePatchFile(patchPath) {
  if (!existsSync(patchPath)) return;
  const before = await readFile(patchPath, 'utf8');
  if (!Object.keys(REMOVED_CONFIG_KEYS).some((id) => before.includes(id))) return;
  const document = parseDocument(before, { customTags: [JS_TAG] });
  if (document.errors.length > 0 || !isSeq(document.contents)) return;
  let changed = false;
  for (let i = document.contents.items.length - 1; i >= 0; i--) {
    const item = document.contents.items[i];
    if (!isMap(item) || item.has('insert')) continue;
    const id = item.get('id');
    const drop = typeof id === 'string' && Object.hasOwn(REMOVED_CONFIG_KEYS, id) ? REMOVED_CONFIG_KEYS[id] : undefined;
    if (!drop) continue;
    const config = item.get('config', true);
    if (!isMap(config)) continue;
    let rowChanged = false;
    for (const key of drop) {
      if (config.delete(key)) rowChanged = true;
    }
    if (!rowChanged) continue;
    changed = true;
    if (config.items.length === 0) {
      item.delete('config');
      if (item.items.length === Number(item.has('id')) + Number(item.has('name'))) {
        document.delete(i);
      }
    }
  }
  if (!changed) return;
  let after;
  try {
    after = String(document);
  } catch {
    return;
  }
  const mode = (await stat(patchPath)).mode & 0o777;
  await writeFileAtomic(patchPath, after, { mode });
}

// The shim also admits Android's exact rescue invocation. Consume its official
// reset before adding the bundle, so the CLI cannot replace the result again.
const name = process.argv[2] === '--profile' ? process.argv[3] : 'web';
if (name !== 'web') {
  const { initializeProfileFromDefault } = await import('../dsh/node_modules/@deepseek-ai/dsh/lib/profile-boot.js');
  initializeProfileFromDefault(name, 'web');
  process.argv.splice(4, 2);
}
const dir = resolveProfileDir(name);
const filename = join(dir, 'package.json');
const bundle = '@deepseek-ai/dsh-client-ui-exec-host';
await mkdir(dir, { recursive: true });
await withFileLock(filename, async () => {
  if (!existsSync(filename)) initProfile(dir, PROFILE_TEMPLATES.web.bundles);
  if (name === 'web') await migratePatchFile(join(dir, 'cordis.patch.yml'));
  const manifest = readProfileManifest('dsh-app', dir);
  const dsh = manifest.dsh ?? {};
  const profile = dsh.profile ?? {};
  if (typeof dsh !== 'object' || Array.isArray(dsh) || typeof profile !== 'object' || Array.isArray(profile)) {
    throw new Error('dsh-app: web profile dsh and dsh.profile must be JSON objects');
  }
  const bundles = profile.bundles ?? [];
  if (!Array.isArray(bundles)) throw new Error('dsh-app: web profile bundles must be an array');
  if (bundles.includes(bundle)) return;
  const next = { ...manifest, dsh: { ...dsh, profile: { ...profile, bundles: [...bundles, bundle] } } };
  const mode = (await stat(filename)).mode & 0o777;
  await writeFileAtomic(filename, JSON.stringify(next, null, 2) + '\n', { mode });
});
if (name === 'web') {
  const homePatch = join(dirname(dirname(dir)), 'cordis.patch.yml');
  if (existsSync(homePatch)) {
    await withFileLock(homePatch, () => migratePatchFile(homePatch));
  }
}
