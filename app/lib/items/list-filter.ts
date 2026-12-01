/**
 * Server filter of the items list: port of `buildFilter` in
 * hooks/use-filters.ts (without the rentals-only status conversion).
 */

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

    const isMultiValue = (field: string) => multiValueFields.includes(field);
    const isIidField = (field: string) =>
      field === 'iid' || field.endsWith('.iid');
    const contains = (field: string, value: string) =>
      pb.filter(`${field} ${isMultiValue(field) ? '?~' : '~'} {:q}`, {
        q: value,
      });

    // 37** matches 3700-3799: each * is one digit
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

    // a string replacement would expand `$&`-style patterns of the search text
    const searchFilter = `(${searchConditions.join(' || ')})`;
    filterString = filterString.replace(
      `__SEARCH__:"${searchTerm}"`,
      () => searchFilter,
    );
  }

  return filterString;
}
