import assert from 'node:assert/strict';
import { deleteAccount, goneAccountID } from '../supabase/functions/delete-account/delete-account.ts';

const ME = 'aaaaaaaa-0000-4000-8000-000000000001';
const OTHER = 'bbbbbbbb-0000-4000-8000-000000000002';
const KID = 'cccccccc-0000-4000-8000-000000000003';
const OTHER_KID = 'dddddddd-0000-4000-8000-000000000004';

/** Storage and login service in memory, listing one folder level at a time as Supabase does. */
function world({ files = {}, users = [ME, OTHER], children = { [ME]: [KID], [OTHER]: [OTHER_KID] }, pageLimit = 1000 } = {}) {
  const stored = { artworks: new Set(files.artworks), wallpapers: new Set(files.wallpapers) };
  const w = { stored, users: new Set(users), log: [], fail: {}, onDeleteUser: null };
  w.client = {
    storage: {
      from: (bucket) => ({
        list: async (folder, { limit }) => {
          assert.ok(folder, 'must never list a whole bucket');
          if (w.fail.list) return { data: null, error: { message: 'list failed' } };
          const entries = new Map();
          for (const path of stored[bucket]) {
            if (!path.startsWith(`${folder}/`)) continue;
            const [name, ...rest] = path.slice(folder.length + 1).split('/');
            entries.set(name, { name, id: rest.length ? null : `id-${path}` });
          }
          return { data: [...entries.values()].slice(0, Math.min(limit, pageLimit)), error: null };
        },
        remove: async (paths) => {
          assert.ok(paths.length <= 1000);
          if (w.fail.remove) return { data: null, error: { message: 'remove failed' } };
          const removed = paths.filter((path) => !w.fail.stuck?.(path) && stored[bucket].delete(path));
          w.log.push(`remove ${bucket}`);
          return { data: removed.map((name) => ({ name })), error: null };
        },
      }),
    },
    from: (table) => {
      assert.equal(table, 'children');
      let owner;
      const query = {
        select: () => query,
        eq: (column, value) => { assert.equal(column, 'profile_id'); owner = value; return query; },
        order: () => query,
        range: async (from, to) => w.fail.children
          ? { data: null, error: { message: 'children failed' } }
          : {
            data: (w.users.has(owner) ? children[owner] ?? [] : [])
              .slice(from, Math.min(to + 1, from + pageLimit)).map((id) => ({ id })),
            error: null,
          },
      };
      return query;
    },
    auth: {
      admin: {
        deleteUser: async (id) => {
          if (w.fail.user) return { error: { code: 'unexpected_failure', message: 'nope' } };
          w.log.push(`delete user ${id}`);
          if (!w.users.delete(id)) return { error: { code: 'user_not_found', message: 'gone' } };
          w.onDeleteUser?.();
          return { error: null };
        },
      },
    },
  };
  return w;
}

const others = {
  artworks: [`${OTHER}/${OTHER_KID}/theirs.jpg`],
  wallpapers: [`${OTHER_KID}/theirs.png`],
};
const mine = {
  artworks: [
    `${ME}/${KID}/new.jpg`,
    `${ME.toUpperCase()}/${KID.toUpperCase()}/old.png`,
    `${ME.toUpperCase()}/${KID}/mixed.png`,
    `${ME}/no-such-child/leftover.jpg`,
    `${ME}/loose.jpg`,
  ],
  wallpapers: [`${KID}/one.png`, `${KID.toUpperCase()}/two.png`],
};
const both = () => ({
  artworks: [...mine.artworks, ...others.artworks],
  wallpapers: [...mine.wallpapers, ...others.wallpapers],
});
const assertOnlyOthersLeft = (w) => {
  assert.deepEqual([...w.stored.artworks], others.artworks);
  assert.deepEqual([...w.stored.wallpapers], others.wallpapers);
};

// Everything goes, in both name styles, and nobody else loses anything.
{
  const w = world({ files: both() });
  await deleteAccount(w.client, ME);
  assertOnlyOthersLeft(w);
  assert.deepEqual([...w.users], [OTHER]);
  assert.equal(w.log.at(-1), `delete user ${ME}`, 'files must go before the login');
}

// More files than one listing returns, and more children than one page.
{
  const kids = Array.from({ length: 5 }, (_, i) => `cccccccc-0000-4000-8000-00000000010${i}`);
  const w = world({
    files: {
      artworks: [...Array.from({ length: 2345 }, (_, i) => `${ME}/${KID}/${i}.jpg`), ...others.artworks],
      wallpapers: [...kids.map((kid) => `${kid}/w.png`), ...others.wallpapers],
    },
    children: { [ME]: kids },
  });
  await deleteAccount(w.client, ME);
  assertOnlyOthersLeft(w);

  const small = world({
    files: { wallpapers: [...kids.map((kid) => `${kid}/w.png`), ...others.wallpapers], artworks: others.artworks },
    children: { [ME]: kids },
    pageLimit: 2,
  });
  await deleteAccount(small.client, ME);
  assertOnlyOthersLeft(small);
}

// Any failure before the login goes must keep the login, so the parent can try again.
for (const fail of [{ list: true }, { remove: true }, { children: true }, { stuck: (path) => path.endsWith('old.png') }]) {
  const w = world({ files: both() });
  w.fail = fail;
  await assert.rejects(deleteAccount(w.client, ME));
  assert.ok(w.users.has(ME), `login must survive ${Object.keys(fail)}`);
  w.fail = {};
  await deleteAccount(w.client, ME);
  assertOnlyOthersLeft(w);
  assert.ok(!w.users.has(ME));
}

// The login itself can't be deleted: say so, then finish on the next try.
{
  const w = world({ files: both() });
  w.fail = { user: true };
  await assert.rejects(deleteAccount(w.client, ME));
  w.fail = {};
  await deleteAccount(w.client, ME);
  assert.ok(!w.users.has(ME));
}

// Files that land while the login is being deleted are cleared too.
{
  const w = world({ files: both() });
  w.onDeleteUser = () => {
    w.stored.artworks.add(`${ME}/${KID}/late.jpg`);
    w.stored.wallpapers.add(`${KID}/late.png`);
  };
  await deleteAccount(w.client, ME);
  assert.ok(![...w.stored.artworks, ...w.stored.wallpapers].some((path) => path.includes('late')));
}

// Asking again after the account is gone succeeds and clears stray photos.
{
  const w = world({ files: { artworks: [`${ME}/${KID}/late.jpg`, ...others.artworks], wallpapers: others.wallpapers }, users: [OTHER] });
  await deleteAccount(w.client, ME);
  assertOnlyOthersLeft(w);
  assert.deepEqual([...w.users], [OTHER]);
}

// A malformed ID must never reach storage, where an empty folder means the whole bucket.
for (const id of ['', 'x', '../other', `${ME}/`, undefined]) {
  const w = world({ files: both() });
  await assert.rejects(deleteAccount(w.client, id));
  assert.deepEqual(w.log, []);
}

// Only the login service's own "no such user" proves a genuine sign-in for a deleted account.
const token = (claims) => `h.${Buffer.from(JSON.stringify(claims)).toString('base64url')}.s`;
assert.equal(goneAccountID(token({ sub: ME }), { code: 'user_not_found' }), ME);
for (const code of ['bad_jwt', 'session_not_found', undefined]) {
  assert.equal(goneAccountID(token({ sub: ME }), { code }), null);
}
assert.equal(goneAccountID(token({}), { code: 'user_not_found' }), null);
assert.equal(goneAccountID(token({ sub: 'x' }), { code: 'user_not_found' }), null);
assert.equal(goneAccountID('garbage', { code: 'user_not_found' }), null);

console.log('delete account tests passed');
