/**
 * Server filter of the reservations list: port of `buildFilter` in the React
 * hook hooks/use-filters.ts
 */

import type { EntityFilterConfig } from '@/lib/filters/filter-configs';
import {
  buildPocketBaseFilter,
  type ActiveFilter,
} from '@/lib/filters/filter-utils';
import { pb } from '@/lib/pocketbase/client';

/**
 * iid range condition for wildcard searches (37** → 3700–3799). On a
 * multi-relation the two bounds may be met by different related records, so
 * small ranges are enumerated. Returns null for ranges beyond safe integers.
 */
function buildIidRangeCondition(
  field: string,
  min: number,
  max: number,
  isMultiValue: boolean,
): string | null {
  if (!Number.isSafeInteger(max)) return null;
  if (!isMultiValue) {
    return `(${field} >= ${min} && ${field} <= ${max})`;
  }
  if (max - min < 10) {
    const values = Array.from(
      { length: max - min + 1 },
      (_, i) => `${field} ?= ${min + i}`,
    );
    return `(${values.join(' || ')})`;
  }
  return `(${field} ?>= ${min} && ${field} ?<= ${max})`;
}

/** PocketBase filter string from the active filters and the search query */
export function buildListFilter(
  activeFilters: ActiveFilter[],
  searchQuery: string,
  config: EntityFilterConfig,
): string {
  const multiValueFields = config.multiValueFields ?? [];
  let filterString = buildPocketBaseFilter(activeFilters, searchQuery, {
    multiValueFields,
  });

  if (searchQuery && searchQuery.trim()) {
    const searchTerm = searchQuery;
    const searchConditions: string[] = [];

    // Multi-relation paths (items.name) need the any-of operators
    const isMultiValue = (field: string) => multiValueFields.includes(field);
    const isIidField = (field: string) =>
      field === 'iid' || field.endsWith('.iid');
    // field names come from the config; only the value is user input
    const contains = (field: string, value: string) =>
      pb.filter(`${field} ${isMultiValue(field) ? '?~' : '~'} {:q}`, {
        q: value,
      });

    // 37** matches 3700-3799: each * is one digit position
    const wildcardMatch = searchTerm.match(/^(\d+)(\*+)$/);
    const numericMatch = searchTerm.match(/^0*(\d+)$/);

    if (wildcardMatch) {
      const prefix = wildcardMatch[1];
      const multiplier = Math.pow(10, wildcardMatch[2].length);
      const minValue = parseInt(prefix, 10) * multiplier;
      const maxValue = minValue + multiplier - 1;

      config.searchFields.forEach((field) => {
        if (isIidField(field)) {
          const range = buildIidRangeCondition(
            field,
            minValue,
            maxValue,
            isMultiValue(field),
          );
          if (range) searchConditions.push(range);
        } else {
          searchConditions.push(contains(field, prefix));
        }
      });
    } else if (numericMatch) {
      const numericValue = parseInt(numericMatch[1], 10);

      config.searchFields.forEach((field) => {
        if (isIidField(field)) {
          const op = isMultiValue(field) ? '?=' : '=';
          searchConditions.push(`${field} ${op} ${numericValue}`);
        } else {
          searchConditions.push(contains(field, searchTerm));
        }
      });
    } else {
      config.searchFields.forEach((field) => {
        searchConditions.push(contains(field, searchTerm));
      });
    }

    // Function replacement: a string would expand `$&`-style patterns
    const searchFilter = `(${searchConditions.join(' || ')})`;
    filterString = filterString.replace(
      `__SEARCH__:"${searchTerm}"`,
      () => searchFilter,
    );
  }

  return filterString;
}
