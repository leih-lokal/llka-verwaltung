/**
 * Rental Queue Item Component
 * Displays a compact rental card in the System Check Mode queue
 */

import type { TOC } from '@ember/component/template-only';
import { t } from 'ember-intl';
import { eq } from 'ember-truth-helpers';
import type { RentalExpanded } from '@/types';
import CheckIcon from '~icons/lucide/check';
import ChevronRightIcon from '~icons/lucide/chevron-right';
import SquareIcon from '~icons/lucide/square';

export type QueueItemStatus = 'processed' | 'current' | 'pending';

interface RentalQueueItemSignature {
  Args: {
    rental: RentalExpanded;
    status: QueueItemStatus;
  };
}

const byStatus = (
  status: QueueItemStatus,
  processed: string,
  current: string,
  pending: string,
) =>
  status === 'processed' ? processed : status === 'current' ? current : pending;

const containerClass = (status: QueueItemStatus) =>
  `relative p-3 border-2 transition-all ${byStatus(
    status,
    'border-amber-800 bg-amber-950/20 opacity-60',
    'border-amber-500 bg-amber-950/40 crt-pulse-glow',
    'border-amber-700/50 bg-black/50',
  )}`;

const textClass = (status: QueueItemStatus) =>
  byStatus(
    status,
    'text-amber-800',
    'text-amber-500 crt-text-glow',
    'text-amber-700',
  );

const iconClass = (status: QueueItemStatus) =>
  `size-4 flex-shrink-0 ${byStatus(status, 'text-amber-800', 'text-amber-500', 'text-amber-700')}`;

const padded = (iid: number) => String(iid).padStart(4, '0');
const itemCount = (rental: RentalExpanded) => rental.expand?.items?.length || 0;

export const RentalQueueItem: TOC<RentalQueueItemSignature> = <template>
  <div class={{containerClass @status}}>
    <div class="flex items-start gap-3">
      {{#if (eq @status "processed")}}
        <CheckIcon class={{iconClass @status}} />
      {{else if (eq @status "current")}}
        <ChevronRightIcon class={{iconClass @status}} />
      {{else}}
        <SquareIcon class={{iconClass @status}} />
      {{/if}}

      <div class="flex-1 min-w-0 space-y-1">
        {{#if @rental.expand.customer}}
          <div class="flex items-baseline gap-2">
            <span class="font-mono text-sm font-bold {{textClass @status}}">
              #{{padded @rental.expand.customer.iid}}
            </span>
            <span
              class="text-sm font-semibold truncate
                {{if (eq @status 'current') 'text-white' 'text-white/80'}}"
            >
              {{@rental.expand.customer.firstname}}
              {{@rental.expand.customer.lastname}}
            </span>
          </div>
        {{else}}
          <p class="text-sm text-amber-400">{{t
              "system-check.customer-not-found"
            }}</p>
        {{/if}}

        <p
          class="text-xs font-mono
            {{if (eq @status 'current') 'text-white/70' 'text-white/50'}}"
        >
          {{t "system-check.item-count" count=(itemCount @rental)}}
        </p>
      </div>
    </div>

    {{#if (eq @status "current")}}
      <div
        class="absolute top-0 left-0 w-3 h-3 border-l-2 border-t-2 border-white"
      ></div>
      <div
        class="absolute top-0 right-0 w-3 h-3 border-r-2 border-t-2 border-white"
      ></div>
      <div
        class="absolute bottom-0 left-0 w-3 h-3 border-l-2 border-b-2 border-white"
      ></div>
      <div
        class="absolute bottom-0 right-0 w-3 h-3 border-r-2 border-b-2 border-white"
      ></div>
    {{/if}}
  </div>
</template>;
