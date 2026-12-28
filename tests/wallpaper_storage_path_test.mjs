import assert from 'node:assert/strict';
import { wallpaperStoragePath } from '../supabase/functions/check-wallpaper/storage-path.ts';

const path = 'child-id/wallpaper-id.png';
// Rows written so far hold a public URL; a bare path is also accepted.
assert.equal(wallpaperStoragePath(`https://x.supabase.co/storage/v1/object/public/wallpapers/${path}`), path);
assert.equal(wallpaperStoragePath(`https://x.supabase.co/storage/v1/object/public/wallpapers/${path}?t=1`), path);
assert.equal(wallpaperStoragePath(path), path);

// Anything that is not a wallpaper file must not be signed or handed to the app.
assert.equal(wallpaperStoragePath(null), null);
assert.equal(wallpaperStoragePath(''), null);
assert.equal(wallpaperStoragePath('https://elsewhere.example/picture.png'), null);
assert.equal(wallpaperStoragePath('https://x.supabase.co/storage/v1/object/public/artworks/a/b.png'), null);

console.log('wallpaper storage path tests passed');
