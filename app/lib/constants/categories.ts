/**
 * Item category constants and utilities
 */

import { ItemCategory } from '@/types';
import { translate, translatedOptions } from '@/lib/i18n';

/**
 * Category labels (German) - these are the actual values stored in the database
 */
export const CATEGORY_LABELS: Record<ItemCategory, string> = {
  [ItemCategory.Kitchen]: 'Küche',
  [ItemCategory.Household]: 'Haushalt',
  [ItemCategory.Garden]: 'Garten',
  [ItemCategory.Kids]: 'Kinder',
  [ItemCategory.Leisure]: 'Freizeit',
  [ItemCategory.DIY]: 'Heimwerken',
  [ItemCategory.Other]: 'Sonstige',
};

/**
 * German category values as stored in PocketBase
 */
export const GERMAN_CATEGORIES = {
  KITCHEN: 'Küche',
  HOUSEHOLD: 'Haushalt',
  GARDEN: 'Garten',
  KIDS: 'Kinder',
  LEISURE: 'Freizeit',
  DIY: 'Heimwerken',
  OTHER: 'Sonstige',
} as const;

/**
 * Array of all German category values
 */
export const GERMAN_CATEGORY_VALUES = Object.values(GERMAN_CATEGORIES);

/**
 * English key of a category, from either the stored German value or the
 * English key itself; undefined for unknown values.
 */
function categoryKey(category: string): ItemCategory | undefined {
  const fromGerman = (
    Object.entries(CATEGORY_LABELS) as [ItemCategory, string][]
  ).find(([, german]) => german === category)?.[0];
  if (fromGerman) return fromGerman;
  return (Object.values(ItemCategory) as string[]).includes(category)
    ? (category as ItemCategory)
    : undefined;
}

/**
 * Category options for selects/filters. Values are the German strings stored
 * in PocketBase; labels are translated (`category.<key>`) for display only.
 */
export const CATEGORY_OPTIONS = translatedOptions(
  GERMAN_CATEGORY_VALUES,
  (value) => `category.${categoryKey(value)}`,
);

/**
 * Display label of a category (stored German value or English key), in the
 * UI language. Unknown values are shown as stored.
 */
export function getCategoryLabel(category: string): string {
  const key = categoryKey(category);
  return key ? translate(`category.${key}`) : category;
}
