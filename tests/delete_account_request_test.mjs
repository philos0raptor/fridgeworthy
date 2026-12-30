// Runs the delete-account request handler with the login service and storage replaced by fakes.
import assert from 'node:assert/strict';
import { registerHooks } from 'node:module';

const ME = 'aaaaaaaa-0000-4000-8000-000000000001';
const OTHER = 'bbbbbbbb-0000-4000-8000-000000000002';
let handler, login, deleted, removeFails;

globalThis.Deno = { env: { get: (name) => `env:${name}` } };
globalThis.fakeServe = (h) => { handler = h; };
globalThis.fakeCreateClient = (_url, key) => {
  assert.equal(key, 'env:SUPABASE_SERVICE_ROLE_KEY');
  const page = { select: () => page, eq: () => page, order: () => page, range: async () => ({ data: [], error: null }) };
  return {
    auth: {
      getUser: async (token) => login(token),
      admin: { deleteUser: async (id) => { deleted.push(id); return { error: null }; } },
    },
    from: () => page,
    storage: { from: () => ({ list: async () => removeFails ? { data: null, error: { message: 'secret detail' } } : { data: [], error: null } }) },
  };
};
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
await import('../supabase/functions/delete-account/index.ts');

const refuse = (status, code) => () => ({ data: { user: null }, error: { status, code, message: 'no' } });
const token = `h.${Buffer.from(JSON.stringify({ sub: ME })).toString('base64url')}.s`;
async function send({ method = 'POST', auth = `Bearer ${token}`, body } = {}) {
  deleted = [];
  const reply = await handler(new Request('http://x/', { method, headers: auth ? { Authorization: auth } : {}, body }));
  return [reply.status, await reply.json()];
}
const quiet = console.error;
console.error = () => {};

login = (given) => { assert.equal(given, token); return { data: { user: { id: ME } }, error: null }; };
assert.deepEqual(await send(), [200, { deleted: true }]);
assert.deepEqual(deleted, [ME]);

// Naming another account in the request changes nothing.
await send({ body: JSON.stringify({ id: OTHER, account_id: OTHER, user_id: OTHER }) });
assert.deepEqual(deleted, [ME]);

assert.equal((await send({ method: 'GET' }))[0], 405);
assert.equal((await send({ auth: null }))[0], 401);
assert.deepEqual(deleted, []);

// A forged or signed-out token is refused even though it names an account.
for (const code of ['bad_jwt', 'session_not_found']) {
  login = refuse(403, code);
  assert.equal((await send())[0], 401);
  assert.deepEqual(deleted, []);
}

// Unreachable login service: a failure to retry, not "signed out".
for (const status of [0, undefined, 503]) {
  login = refuse(status);
  assert.equal((await send())[0], 500);
  assert.deepEqual(deleted, []);
}

// The account is already gone: finish and say so.
login = refuse(403, 'user_not_found');
assert.deepEqual(await send(), [200, { deleted: true }]);

// A failure never claims success, deletes the login, or shows internal details.
login = () => ({ data: { user: { id: ME } }, error: null });
removeFails = true;
const [status, reply] = await send();
assert.equal(status, 500);
assert.ok(!('deleted' in reply) && !JSON.stringify(reply).includes('secret'));
assert.deepEqual(deleted, []);

console.error = quiet;
console.log('delete account request tests passed');
