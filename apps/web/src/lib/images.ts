// Responsive copies of the licensed photos in apps/web/public/images. Each variant sits next to
// its original as name-<width>.webp (resized with macOS sips, encoded with cwebp; see
// docs/design/marketplace-redesign.md). Paths not listed here, including supplier photos, are
// returned unchanged so they keep loading exactly as before. harbour-house.webp is deliberately
// left out: tests/browser/flight-and-retry.mjs blocks that exact URL to exercise the photo fallback.

type Source = { width: number; height: number; variants: readonly number[] };

const destination = (height: number): Source => ({ width: 1200, height, variants: [160, 480, 800] });
const stay = (height: number): Source => ({ width: 1000, height, variants: [480] });

export const imageManifest: Record<string, Source> = {
  "/images/home/hero-cove.webp": { width: 2400, height: 1029, variants: [960, 1600] },
  // Home hero (LCP image): phones load the 640 or 1024 copy instead of the 1536 original.
  "/images/journey/sail.webp": { width: 1536, height: 1024, variants: [640, 768, 1024] },
  "/images/journey/air.webp": { width: 1536, height: 1024, variants: [640, 768, 1024] },
  "/images/journey/drive.webp": { width: 1536, height: 1024, variants: [640, 768, 1024] },
  "/images/home/wing-clouds.webp": { width: 1400, height: 934, variants: [700] },
  "/images/home/business-lounge.webp": { width: 1400, height: 1045, variants: [700] },
  "/images/home/shoreline.webp": { width: 1200, height: 1500, variants: [600] },
  "/images/destinations/banff.webp": destination(675),
  "/images/destinations/london.webp": destination(800),
  "/images/destinations/muskoka.webp": destination(675),
  "/images/destinations/new-york.webp": destination(800),
  "/images/destinations/paris.webp": destination(798),
  "/images/destinations/quebec-city.webp": destination(800),
  "/images/destinations/tofino.webp": destination(800),
  "/images/destinations/tokyo.webp": destination(799),
  "/images/destinations/toronto.webp": destination(800),
  "/images/destinations/vancouver.webp": destination(800),
  "/images/destinations/whistler.webp": destination(800),
  "/images/stays/banff-pines.webp": stay(666),
  "/images/stays/chesterman-shore.webp": stay(666),
  "/images/stays/coal-harbour.webp": stay(666),
  "/images/stays/creekside-chalet.webp": stay(666),
  "/images/stays/harbourfront.webp": stay(668),
  "/images/stays/lake-rosseau.webp": stay(666),
  "/images/stays/maison-rempart.webp": stay(666),
  "/images/stays/midtown-lantern.webp": stay(666),
  "/images/stays/rive-gauche.webp": stay(667),
  "/images/stays/shibuya-garden.webp": stay(667),
  "/images/stays/southbank-house.webp": stay(666),
  "/images/stays/yorkville-court.webp": stay(666),
};

export function variantPath(path: string, width: number) {
  return path.replace(/\.webp$/, `-${width}.webp`);
}

export type ResponsiveImage = { src: string; srcSet?: string; sizes?: string; width?: number; height?: number };

/**
 * Attributes for an <img>: the original as src, every listed width in srcSet, and the intrinsic
 * size so the browser reserves space. `sizes` describes the rendered width (default 100vw).
 */
export function responsiveImage(path: string, sizes = "100vw"): ResponsiveImage {
  const source = imageManifest[path];
  if (!source) return { src: path };
  const srcSet = [...source.variants.map((width) => `${variantPath(path, width)} ${width}w`), `${path} ${source.width}w`].join(", ");
  return { src: path, srcSet, sizes, width: source.width, height: source.height };
}

/** The smallest listed copy at least `minWidth` wide, for fixed-size thumbnails. */
export function thumbnail(path: string, minWidth: number): ResponsiveImage {
  const source = imageManifest[path];
  if (!source) return { src: path };
  const width = source.variants.find((candidate) => candidate >= minWidth);
  return {
    src: width ? variantPath(path, width) : path,
    width: width ?? source.width,
    height: Math.round((source.height * (width ?? source.width)) / source.width),
  };
}
