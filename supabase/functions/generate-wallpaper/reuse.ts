type Artwork = { id: string; image_url: string };
type StoredFile = { name: string; created_at?: string | null };
type PreviousWallpaper = { artwork_ids: string[] | null; created_at: string };

/** Storage folder shared by a child's artwork files. */
export function artworkFolder(artworks: Pick<Artwork, "image_url">[]): string | null {
  const path = artworks[0]?.image_url;
  const slash = path?.lastIndexOf("/") ?? -1;
  return path && slash > 0 ? path.slice(0, slash) : null;
}

/**
 * Whether a finished wallpaper no longer matches the drawings it would be made from now.
 * Replacing a photo keeps the artwork id, so newer files count as a change too. A file with
 * no known upload time does not: a false "changed" would bill for an identical wallpaper.
 */
export function artworkChanged(
  previous: PreviousWallpaper,
  artworks: Artwork[],
  files: StoredFile[],
): boolean {
  const used = new Set(previous.artwork_ids ?? []);
  if (used.size !== artworks.length || artworks.some(({ id }) => !used.has(id))) return true;

  const uploadedAt = new Map(files.map((file) => [file.name, Date.parse(file.created_at ?? "")]));
  const madeAt = Date.parse(previous.created_at);
  return artworks.some(({ image_url }) =>
    (uploadedAt.get(image_url.slice(image_url.lastIndexOf("/") + 1)) ?? NaN) > madeAt
  );
}
