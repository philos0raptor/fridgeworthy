import assert from 'node:assert/strict';
import { artworkFolder, artworkChanged } from '../supabase/functions/generate-wallpaper/reuse.ts';

const rhino = { id: 'a', image_url: 'profile/child/rhino.jpg' };
const girl = { id: 'b', image_url: 'profile/child/girl.jpg' };
const madeAt = '2026-12-27T06:19:09Z';
const uploads = [
  { name: 'rhino.jpg', created_at: '2026-12-27T06:18:00Z' },
  { name: 'girl.jpg', created_at: '2026-12-27T06:18:30Z' },
];
const previous = (ids) => ({ artwork_ids: ids, created_at: madeAt });

// The same drawings must reuse the finished wallpaper, so nobody is billed twice.
assert.equal(artworkChanged(previous(['a', 'b']), [rhino, girl], uploads), false);
assert.equal(artworkChanged(previous(['b', 'a']), [rhino, girl], uploads), false);

// Added, removed, or swapped drawings need a new wallpaper.
assert.equal(artworkChanged(previous(['a']), [rhino, girl], uploads), true);
assert.equal(artworkChanged(previous(['a', 'b']), [rhino], uploads), true);
assert.equal(artworkChanged(previous(['a', 'c']), [rhino, girl], uploads), true);
assert.equal(artworkChanged(previous(null), [rhino], uploads), true);

// Replacing a photo keeps the artwork id but points at a newer file.
const replaced = [{ name: 'rhino.jpg', created_at: '2026-12-27T07:00:00Z' }];
assert.equal(artworkChanged(previous(['a']), [rhino], replaced), true);

// Without upload times, matching ids are enough: never charge on a guess.
assert.equal(artworkChanged(previous(['a']), [rhino], []), false);

assert.equal(artworkFolder([rhino]), 'profile/child');
assert.equal(artworkFolder([]), null);

console.log('wallpaper reuse tests passed');
