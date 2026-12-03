/**
 * Overdue Rental Card
 * Individual rental card with quick actions
 */
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { on } from '@ember/modifier';
import type RouterService from '@ember/routing/router-service';
import { type Registry as Services, service } from '@ember/service';
import { t } from 'ember-intl';
import config from 'llka-verwaltung/config/environment';
import { ExtendDialog } from '@/components/overdue/extend-dialog';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { cn } from '@/lib/utils';
import {
  calculateDaysOverdue,
  formatDate,
  formatFullName,
} from '@/lib/utils/formatting';
import type { OverdueSeverity } from '@/lib/utils/overdue';
import type { RentalExpanded } from '@/types';
import CalendarIcon from '~icons/lucide/calendar';
import ClockIcon from '~icons/lucide/clock';
import ExternalLinkIcon from '~icons/lucide/external-link';
import MessageSquareIcon from '~icons/lucide/message-square';
import PackageIcon from '~icons/lucide/package';
import UserIcon from '~icons/lucide/user';

export interface OverdueRentalCardSignature {
  Args: {
    /** The unreturned rental, with customer and items expanded */
    rental: RentalExpanded;
    /** Severity bucket; sets the card colours */
    variant: OverdueSeverity;
    /** Called after the rental was extended */
    onUpdated: () => void;
  };
}

const variantBgStyles: Record<OverdueSeverity, string> = {
  severely_critical:
    'bg-red-50 dark:bg-red-950/10 border-red-200 dark:border-red-900',
  critical:
    'bg-orange-50 dark:bg-orange-950/10 border-orange-200 dark:border-orange-900',
  overdue:
    'bg-yellow-50 dark:bg-yellow-950/10 border-yellow-200 dark:border-yellow-900',
  due_today:
    'bg-blue-50 dark:bg-blue-950/10 border-blue-200 dark:border-blue-900',
  due_soon:
    'bg-gray-50 dark:bg-gray-950/10 border-gray-200 dark:border-gray-900',
};

export class OverdueRentalCard extends Component<OverdueRentalCardSignature> {
  @service declare intl: Services['intl'];
  @service declare router: RouterService;

  @tracked extendDialogOpen = false;

  get cardClass() {
    return cn(
      'p-4 rounded-lg border transition-all hover:shadow-md',
      variantBgStyles[this.args.variant],
    );
  }

  get customer() {
    return this.args.rental.expand?.customer;
  }

  get customerName() {
    return this.customer
      ? formatFullName(this.customer.firstname, this.customer.lastname)
      : this.intl.t('overdue.card.unknown-customer');
  }

  get customerUrl() {
    return `${config.rootURL}customers?view=${this.customer?.id ?? ''}`;
  }

  get rentalUrl() {
    return `${config.rootURL}rentals?view=${this.args.rental.id}`;
  }

  get itemsText() {
    const itemCount = this.args.rental.items?.length || 0;
    const firstItem = this.args.rental.expand?.items?.[0];
    return firstItem
      ? `${String(firstItem.iid).padStart(4, '0')} ${firstItem.name}${itemCount > 1 ? ` +${itemCount - 1}` : ''}`
      : this.intl.t('overdue.card.item-count', { count: itemCount });
  }

  get daysOverdue() {
    return calculateDaysOverdue(
      this.args.rental.returned_on,
      this.args.rental.expected_on,
    );
  }

  get isOverdue() {
    return this.daysOverdue > 0;
  }

  get daysUntilDue() {
    return this.daysOverdue < 0 ? Math.abs(this.daysOverdue) : 0;
  }

  openExtendDialog = () => (this.extendDialogOpen = true);
  setExtendDialogOpen = (open: boolean) => (this.extendDialogOpen = open);

  openRental = (event: MouseEvent) => {
    if (event.metaKey || event.ctrlKey || event.shiftKey) return;
    event.preventDefault();
    void this.router.transitionTo(`/rentals?view=${this.args.rental.id}`);
  };

  <template>
    <div class={{this.cardClass}}>
      <div class="flex items-start justify-between gap-4">
        <div class="flex-1 min-w-0 space-y-2">
          <div class="flex items-center gap-2">
            <UserIcon class="h-4 w-4 text-muted-foreground flex-shrink-0" />
            <span
              class="font-semibold text-base truncate"
            >{{this.customerName}}</span>
            {{#if this.customer}}
              <a
                href={{this.customerUrl}}
                class="text-xs text-blue-600 hover:underline flex items-center gap-1"
                target="_blank"
                rel="noopener"
              >
                {{t "overdue.card.details"}}
                <ExternalLinkIcon class="h-3 w-3" />
              </a>
            {{/if}}
          </div>

          <div class="flex items-center gap-2 text-sm text-muted-foreground">
            <PackageIcon class="h-4 w-4 flex-shrink-0" />
            <span class="truncate">{{this.itemsText}}</span>
          </div>

          <div class="flex flex-wrap items-center gap-3 text-sm">
            <div class="flex items-center gap-1.5">
              <CalendarIcon class="h-3.5 w-3.5 text-muted-foreground" />
              <span class="text-muted-foreground">{{t
                  "overdue.card.return-date"
                }}</span>
              <span class="font-medium {{if this.isOverdue 'text-red-600'}}">
                {{formatDate @rental.expected_on}}
              </span>
            </div>

            {{#if this.isOverdue}}
              <Badge @variant="destructive" @class="text-xs">
                <ClockIcon class="h-3 w-3 mr-1" />
                {{t "overdue.card.days-overdue" count=this.daysOverdue}}
              </Badge>
            {{else if this.daysUntilDue}}
              <Badge @variant="outline" @class="text-xs">
                <ClockIcon class="h-3 w-3 mr-1" />
                {{t "overdue.card.due-in" count=this.daysUntilDue}}
              </Badge>
            {{/if}}
          </div>

          {{#if @rental.remark}}
            <div
              class="flex items-start gap-2 text-sm text-muted-foreground italic"
            >
              <MessageSquareIcon class="h-4 w-4 flex-shrink-0 mt-0.5" />
              <span>{{@rental.remark}}</span>
            </div>
          {{/if}}
        </div>

        <div class="flex flex-col gap-2 flex-shrink-0">
          <Button
            @variant="outline"
            @size="sm"
            @class="whitespace-nowrap"
            {{on "click" this.openExtendDialog}}
          >
            {{t "overdue.card.extend"}}
          </Button>

          <Button
            @variant="ghost"
            @size="sm"
            @asChild={{true}}
            @class="whitespace-nowrap"
            as |b|
          >
            <a
              href={{this.rentalUrl}}
              class={{b.classes}}
              {{on "click" this.openRental}}
            >
              {{t "overdue.card.open-rental"}}
            </a>
          </Button>
        </div>
      </div>
    </div>

    <ExtendDialog
      @open={{this.extendDialogOpen}}
      @onOpenChange={{this.setExtendDialogOpen}}
      @rental={{@rental}}
      @onSuccess={{@onUpdated}}
    />
  </template>
}
