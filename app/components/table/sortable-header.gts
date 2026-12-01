/**
 * Sortable table header component
 */

import type { TOC } from '@ember/component/template-only';
import { on } from '@ember/modifier';
import { eq } from 'ember-truth-helpers';
import { Button } from '@/components/ui/button';
import type { SortDirection } from '@/lib/list/column-visibility';
import ArrowDown from '~icons/lucide/arrow-down';
import ArrowUp from '~icons/lucide/arrow-up';
import ArrowUpDown from '~icons/lucide/arrow-up-down';

export type { SortDirection };

/**
 * aria-sort value for the header cell (<th>) of a column. Only the sorted
 * column carries the attribute.
 */
export function ariaSort(
  direction: SortDirection,
): 'ascending' | 'descending' | undefined {
  return direction === 'asc'
    ? 'ascending'
    : direction === 'desc'
      ? 'descending'
      : undefined;
}

export interface SortableHeaderSignature {
  Args: {
    /** Column label; the default block replaces it (for an icon label) */
    label?: string;
    /** Accessible name, required when the label is only an icon */
    ariaLabel?: string;
    /** Current sort direction for this column */
    sortDirection: SortDirection;
    onSort: () => void;
    /** Is sorting currently disabled (e.g., during loading) */
    disabled?: boolean;
    class?: string;
  };
  Blocks: { default: [] };
}

function headerClass(className?: string) {
  return `-ml-3 h-8 data-[state=open]:bg-accent ${className ?? ''}`;
}

export const SortableHeader: TOC<SortableHeaderSignature> = <template>
  <Button
    @variant="ghost"
    @size="sm"
    @disabled={{@disabled}}
    @class={{headerClass @class}}
    aria-label={{@ariaLabel}}
    title={{@ariaLabel}}
    {{on "click" @onSort}}
  >
    <span class="font-bold">
      {{#if (has-block)}}{{yield}}{{else}}{{@label}}{{/if}}
    </span>
    {{#if (eq @sortDirection "asc")}}
      <ArrowUp class="ml-2 h-4 w-4" />
    {{else if (eq @sortDirection "desc")}}
      <ArrowDown class="ml-2 h-4 w-4" />
    {{else}}
      <ArrowUpDown class="ml-2 h-4 w-4" />
    {{/if}}
  </Button>
</template>;
