/**
 * Server filter of a list page: port of `buildFilter` in the React hook
 * hooks/use-filters.ts (active filters plus the search term over the
 * config's search fields).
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
    const searchConditions: string[] = [];
    const isMultiValue = (field: string) => multiValueFields.includes(field);
    const isIidField = (field: string) =>
      field === 'iid' || field.endsWith('.iid');
    // field names come from the config; only the value is user input
    const contains = (field: string, value: string) =>
      pb.filter(`${field} ${isMultiValue(field) ? '?~' : '~'} {:q}`, {
        q: value,
      });

    // 37** matches the iids 3700–3799: each * is one digit
    const wildcardMatch = searchQuery.match(/^(\d+)(\*+)$/);
    // Leading zeros are ignored: 0451 finds 451
    const numericMatch = searchQuery.match(/^0*(\d+)$/);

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
          searchConditions.push(contains(field, searchQuery));
        }
      });
    } else {
      config.searchFields.forEach((field) => {
        searchConditions.push(contains(field, searchQuery));
      });
    }

    // Function replacement: a string replacement would expand `$&` patterns
    // of the search text
    const searchFilter = `(${searchConditions.join(' || ')})`;
    filterString = filterString.replace(
      `__SEARCH__:"${searchQuery}"`,
      () => searchFilter,
    );
  }

  return filterString;
}
