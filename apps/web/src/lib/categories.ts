// Hotel categories the synthetic catalog tags (services/api/src/integrations/travel/mock.mjs).
export const hotelCategories = [
  { id: "beachfront", label: "Beachfront" },
  { id: "lakefront", label: "Lakefront" },
  { id: "mountain", label: "Mountain" },
  { id: "ski", label: "Ski" },
  { id: "waterfront", label: "Waterfront" },
  { id: "city", label: "City" },
  { id: "historic", label: "Historic" },
] as const;

export type HotelCategory = (typeof hotelCategories)[number]["id"];

export function categoryLabel(id: string) {
  return hotelCategories.find((category) => category.id === id)?.label;
}
