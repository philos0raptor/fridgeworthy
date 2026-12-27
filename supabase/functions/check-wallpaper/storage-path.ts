const PUBLIC_PREFIX = "/storage/v1/object/public/wallpapers/";

/** Object path in the `wallpapers` bucket for a row's `image_url`, or null if it isn't one. */
export function wallpaperStoragePath(imageURL: string | null): string | null {
  if (!imageURL) return null;
  if (!imageURL.includes("://")) return imageURL;
  const { pathname } = new URL(imageURL);
  return pathname.startsWith(PUBLIC_PREFIX)
    ? decodeURIComponent(pathname.slice(PUBLIC_PREFIX.length)) || null
    : null;
}
