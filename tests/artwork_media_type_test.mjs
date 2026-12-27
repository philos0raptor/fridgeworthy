import assert from 'node:assert/strict';
import { imageMediaType } from '../supabase/functions/describe-artwork/media-type.ts';

assert.equal(imageMediaType(new Uint8Array([0xff, 0xd8, 0xff, 0xe0])), 'image/jpeg');
assert.equal(imageMediaType(new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a])), 'image/png');
assert.equal(imageMediaType(new Uint8Array([1, 2, 3, 4])), null);
assert.equal(imageMediaType(new Uint8Array([])), null);

console.log('artwork media type tests passed');
