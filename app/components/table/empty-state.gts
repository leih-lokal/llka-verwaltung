/**
 * Empty state component for tables
 */

import type { TOC } from '@ember/component/template-only';
import { concat } from '@ember/helper';
import { eq } from 'ember-truth-helpers';
import { t } from 'ember-intl';
import BookOpen from '~icons/lucide/book-open';
import Calendar from '~icons/lucide/calendar';
import Package from '~icons/lucide/package';
import Users from '~icons/lucide/users';

type Entity = 'customers' | 'items' | 'rentals' | 'reservations';

export interface EmptyStateSignature {
  Args: {
    /** Type of entity for contextual messaging */
    entity: Entity;
    /** Whether a search/filter is active */
    hasSearch?: boolean;
  };
}

export const EmptyState: TOC<EmptyStateSignature> = <template>
  {{#if @hasSearch}}
    <div class="text-center py-8">
      <p class="text-muted-foreground">{{t "empty-state.no-search-results"}}</p>
    </div>
  {{else}}
    <div class="flex flex-col items-center justify-center py-16 px-4">
      <div
        class="w-16 h-16 rounded-full bg-muted flex items-center justify-center mb-4"
      >
        {{#if (eq @entity "customers")}}
          <Users class="h-8 w-8 text-muted-foreground" />
        {{else if (eq @entity "items")}}
          <Package class="h-8 w-8 text-muted-foreground" />
        {{else if (eq @entity "rentals")}}
          <BookOpen class="h-8 w-8 text-muted-foreground" />
        {{else}}
          <Calendar class="h-8 w-8 text-muted-foreground" />
        {{/if}}
      </div>
      <h3 class="text-lg font-semibold mb-2">{{t
          (concat "empty-state." @entity ".title")
        }}</h3>
      <p class="text-muted-foreground text-center max-w-md">
        {{t (concat "empty-state." @entity ".prompt")}}
      </p>
    </div>
  {{/if}}
</template>;
