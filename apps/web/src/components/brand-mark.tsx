// The DJL monogram is a folded flight path cutting through the curved side of a D.
export function BrandMark({ size = 39 }: { size?: number }) {
  return (
    <span className="brand-mark" style={{ width: size, height: size }} aria-hidden="true">
      <svg width={size} height={size} viewBox="0 0 44 44" fill="none">
        <path d="M10 3h13a19 19 0 0 1 0 38H2l6-13 19-11-12 1z" fill="currentColor" />
        <path d="M1 17 39 7 21 34l-1-11-14 3 22-13L10 21Z" fill="var(--atlas-sun,var(--color-tint))" />
        <path d="m6 26 22-13-8 10z" fill="var(--desk-fold)" />
      </svg>
    </span>
  );
}
