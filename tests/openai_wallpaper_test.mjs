import assert from 'node:assert/strict';
import { chooseArtwork, wallpaperPrompt } from '../supabase/functions/generate-wallpaper/wallpaper-input.ts';

const artworks = Array.from({ length: 24 }, (_, index) => ({ id: String(index) }));
const selected = chooseArtwork(artworks, 16);
assert.equal(selected.length, 16);
assert.equal(selected[0].id, '0');
assert.equal(selected.at(-1).id, '23');
assert.equal(new Set(selected.map((item) => item.id)).size, 16);
assert.deepEqual(chooseArtwork(artworks.slice(0, 3), 16), artworks.slice(0, 3));
assert.deepEqual(chooseArtwork([], 16), []);

const prompt = wallpaperPrompt({ name: 'Watercolor Garden', description: 'Watercolor on textured paper' }, 3);
assert.match(prompt, /three reference drawings/i);
assert.match(prompt, /one cohesive portrait phone wallpaper/i);
assert.match(prompt, /handwriting/i);
assert.match(prompt, /do not.*invent/i);
assert.match(prompt, /watercolor on textured paper/i);

const original = wallpaperPrompt({ slug: 'original', name: 'Original', description: 'Original composition' }, 6);
assert.match(original, /6 reference drawings/i);
assert.match(original, /do not apply watercolor, pencil, oil paint/i);
assert.doesNotMatch(original, /add a gentle, refined artistic treatment/i);

const oil = wallpaperPrompt({ slug: 'muted-oil-paint', name: 'Muted Oil Paint', description: 'Oil painting' }, 6);
for (const color of ['muted blues', 'dusty pinks', 'ochre', 'sage', 'terracotta']) {
  assert.match(oil, new RegExp(color));
}

console.log('OpenAI wallpaper helper tests passed');
