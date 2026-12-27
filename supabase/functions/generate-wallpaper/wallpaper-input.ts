export function chooseArtwork<T>(artworks: T[], limit = 16): T[] {
  if (limit < 1) return [];
  if (artworks.length <= limit) return artworks;
  if (limit === 1) return [artworks[0]];
  return Array.from({ length: limit }, (_, index) =>
    artworks[Math.round(index * (artworks.length - 1) / (limit - 1))]
  );
}

export function wallpaperPrompt(
  style: { name: string; description: string; slug?: string },
  artworkCount: number,
): string {
  const count = artworkCount === 1 ? "one reference drawing" :
    artworkCount === 2 ? "two reference drawings" :
    artworkCount === 3 ? "three reference drawings" :
    `${artworkCount} reference drawings`;

  const treatment = style.slug === "original"
    ? "Original composition: arrange the children's marks from the drawings together into one harmonious image. Do not apply watercolor, pencil, oil paint, or any other new style. Preserve the original line quality, colors, and paper-like imperfections. "
    : style.slug === "muted-oil-paint"
    ? "Oil paint treatment: use visible soft brushwork and a restrained palette of muted blues, dusty pinks, ochre, sage, and terracotta. Keep the children's distinctive shapes recognizable through the paint. "
    : `Use ${style.name}: ${style.description}. Add a gentle, refined artistic treatment around the original marks. `;

  return `Create one cohesive portrait phone wallpaper from the ${count}. ` +
    `Combine recognizable elements from every drawing into a single composition. ` +
    `Keep the child's original shapes, colors, uneven lines, proportions, and charming imperfections. ` +
    treatment +
    `Do not paste separate sheets of paper or duplicate drawings. Do not invent new people, objects, letters, or names. ` +
    `Protect any handwriting: do not rewrite, typeset, correct, or change it. ` +
    `Leave a calm area near the top center for a phone clock, with the main artwork below it. ` +
    `Fill the tall frame edge to edge with no border, watermark, logo, or photographed tabletop. ` +
    `Avoid photorealistic children and realistic child faces.`;
}
