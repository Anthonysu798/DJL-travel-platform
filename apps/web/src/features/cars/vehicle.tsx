const classes: Record<string, number> = {
  mini: 0,
  economy: 0,
  compact: 1,
  standard: 2,
  intermediate: 2,
  midsize: 2,
  fullsize: 2,
  suv: 3,
  crossover: 3,
  van: 4,
  minivan: 4,
  premium: 5,
  luxury: 5,
};
export function Vehicle({ category }: { category: string }) {
  const key = category.toLowerCase().replace(/[ _-]/g, "");
  const slot = Object.hasOwn(classes, key) ? classes[key] : 1;
  return (
    <div
      aria-hidden
      className="vehicle-art"
      style={{ backgroundPosition: `${(slot % 3) * 50}% ${slot < 3 ? 18 : 87}%` }}
    />
  );
}
