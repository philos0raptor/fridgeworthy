// Runs generate-wallpaper with every service faked, to check what happens to an image that
// finishes after its child or account was deleted. Makes no paid calls.
import assert from 'node:assert/strict';
import { registerHooks } from 'node:module';

const CHILD = 'cccccccc-0000-4000-8000-000000000003';
let handler, job, rowExists, deleteDuringUpload, files, updates;

globalThis.Deno = { env: { get: (name) => `env:${name}` } };
globalThis.EdgeRuntime = { waitUntil: (promise) => { job = promise; } };
globalThis.fakeServe = (h) => { handler = h; };
globalThis.fetch = async (url) => {
  assert.equal(url, 'https://api.openai.com/v1/images/edits');
  return Response.json({ data: [{ b64_json: btoa('image') }] });
};

const single = (data) => ({ data, error: null });
function table(name) {
  let change = null, inserting = false;
  const rows = () => {
    if (name === 'children') return [{ id: CHILD, profile_id: 'p' }];
    if (name === 'style_templates') return [{ id: 's', slug: 'x', name: 'X', description: 'x' }];
    if (name === 'artworks') return [{ id: 'a', image_url: `p/${CHILD}/a.jpg` }];
    if (inserting) return [{ id: 'w' }];
    if (change && rowExists) updates.push(change.status);
    return rowExists ? [{ id: 'w', child_id: CHILD }] : [];
  };
  const query = {
    insert: () => { inserting = true; return query; },
    update: (values) => { change = values; return query; },
    single: async () => single(rows()[0] ?? null),
    maybeSingle: async () => single(rows()[0] ?? null),
    then: (resolve, reject) => Promise.resolve(single(rows())).then(resolve, reject),
  };
  for (const step of ['select', 'eq', 'order', 'limit', 'in', 'gte', 'lt']) query[step] = () => query;
  return query;
}
globalThis.fakeCreateClient = () => ({
  from: table,
  storage: {
    from: () => ({
      download: async () => single(new Blob(['x'], { type: 'image/jpeg' })),
      upload: async (path) => {
        files.add(path);
        if (deleteDuringUpload) rowExists = false;
        return single({});
      },
      remove: async (paths) => { paths.forEach((path) => files.delete(path)); return single([]); },
      getPublicUrl: (path) => ({ data: { publicUrl: `https://x/${path}` } }),
    }),
  },
});
const fakes = {
  'https://deno.land/std@0.168.0/http/server.ts': 'export const serve = globalThis.fakeServe;',
  'https://esm.sh/@supabase/supabase-js@2': 'export const createClient = globalThis.fakeCreateClient;',
};
registerHooks({
  resolve: (specifier, context, next) =>
    fakes[specifier] ? { url: specifier, shortCircuit: true } : next(specifier, context),
  load: (url, context, next) =>
    fakes[url] ? { format: 'module', source: fakes[url], shortCircuit: true } : next(url, context),
});
await import('../supabase/functions/generate-wallpaper/index.ts');

async function generate(deletedLate) {
  rowExists = true;
  deleteDuringUpload = deletedLate;
  files = new Set();
  updates = [];
  const reply = await handler(new Request('http://x/', {
    method: 'POST',
    headers: { Authorization: 'Bearer t' },
    body: JSON.stringify({ child_id: CHILD, style_slug: 'x' }),
  }));
  assert.equal(reply.status, 200);
  await job;
}

await generate(false);
assert.deepEqual([...files], [`${CHILD}/w.png`]);
assert.deepEqual(updates, ['complete']);

await generate(true);
assert.deepEqual([...files], [], 'an image nobody owns must not be kept');
assert.deepEqual(updates, []);

console.log('late wallpaper tests passed');
