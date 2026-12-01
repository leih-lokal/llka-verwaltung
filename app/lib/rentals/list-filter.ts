import type { EntityFilterConfig } from '@/lib/filters/filter-configs';
import {
  buildPocketBaseFilter,
  type ActiveFilter,
} from '@/lib/filters/filter-utils';
import { pb } from '@/lib/pocketbase/client';

function buildIidRangeCondition(
  field: string,
  min: number,
  max: number,
  isMultiValue: boolean,
): string | null {
  if (!Number.isSafeInteger(max)) return null;
  if (!isMultiValue) return `(${field} >= ${min} && ${field} <= ${max})`;
  // on a multi-relation the two bounds may be met by different records
  if (max - min < 10) {
    const values = Array.from(
      { length: max - min + 1 },
      (_, i) => `${field} ?= ${min + i}`,
    );
    return `(${values.join(' || ')})`;
  }
  return `(${field} ?>= ${min} && ${field} ?<= ${max})`;
}

/**
 * PocketBase filter string of the rentals list for the active filters and
 * the search query. Port of `buildFilter` in hooks/use-filters.ts.
 */
export function buildRentalsListFilter(
  activeFilters: ActiveFilter[],
  searchQuery: string,
  config: EntityFilterConfig,
): string {
  const filters = activeFilters.map((filter) =>
    filter.field === '__computed_status__'
      ? { ...filter, field: '__rental_status__' }
      : filter,
  );
  const multiValueFields = config.multiValueFields ?? [];
  const filterString = buildPocketBaseFilter(filters, searchQuery, {
    multiValueFields,
  });
  if (!searchQuery.trim()) return filterString;

  const isMultiValue = (field: string) => multiValueFields.includes(field);
  const isIidField = (field: string) =>
    field === 'iid' || field.endsWith('.iid');
  const contains = (field: string, value: string) =>
    pb.filter(`${field} ${isMultiValue(field) ? '?~' : '~'} {:q}`, {
      q: value,
    });

  // 37** matches the iids 3700–3799: each * is one digit
  const wildcardMatch = searchQuery.match(/^(\d+)(\*+)$/);
  // leading zeros are ignored: 0451 finds 451
  const numericMatch = searchQuery.match(/^0*(\d+)$/);
  const conditions: string[] = [];

  for (const field of config.searchFields) {
    if (wildcardMatch && isIidField(field)) {
      const multiplier = Math.pow(10, wildcardMatch[2].length);
      const min = parseInt(wildcardMatch[1], 10) * multiplier;
      const range = buildIidRangeCondition(
        field,
        min,
        min + multiplier - 1,
        isMultiValue(field),
      );
      if (range) conditions.push(range);
    } else if (wildcardMatch) {
      conditions.push(contains(field, wildcardMatch[1]));
    } else if (numericMatch && isIidField(field)) {
      conditions.push(
        `${field} ${isMultiValue(field) ? '?=' : '='} ${parseInt(numericMatch[1], 10)}`,
      );
    } else {
      conditions.push(contains(field, searchQuery));
    }
  }

  // function replacement: a string would expand `$&` patterns of the search text
  return filterString.replace(
    `__SEARCH__:"${searchQuery}"`,
    () => `(${conditions.join(' || ')})`,
  );
}
