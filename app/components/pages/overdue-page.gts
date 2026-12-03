/**
 * Overdue Management Dashboard
 * Focused workspace for managing overdue rentals with operational metrics
 */
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { on } from '@ember/modifier';
import { type Registry as Services, service } from '@ember/service';
import { t } from 'ember-intl';
import { OverdueSection } from '@/components/overdue/overdue-section';
import { OverdueStatsCards } from '@/components/overdue/overdue-stats-cards';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { UnreturnedRentals } from '@/lib/dashboard/unreturned-rentals';
import { cn } from '@/lib/utils';
import {
  getOverdueSeverity,
  OVERDUE_LEVEL_DAYS,
  type OverdueSeverity,
} from '@/lib/utils/overdue';
import type ToastService from '@/services/toast';
import type { RentalExpanded } from '@/types';
import AlertCircleIcon from '~icons/lucide/circle-alert';
import RefreshCwIcon from '~icons/lucide/refresh-cw';
import { currentLocale } from '@/lib/i18n';

/** Unreturned rentals grouped by severity (thresholds: lib/utils/overdue.ts) */
type CategorizedRentals = Record<OverdueSeverity, RentalExpanded[]>;

export class OverduePage extends Component {
  @service declare intl: Services['intl'];
  @service declare toast: ToastService;

  unreturned = new UnreturnedRentals(this);

  @tracked refreshing = false;
  @tracked lastRefresh = new Date();

  get loading() {
    return this.unreturned.loading || this.refreshing;
  }

  get categorizedRentals(): CategorizedRentals {
    const categorized: CategorizedRentals = {
      severely_critical: [],
      critical: [],
      overdue: [],
      due_today: [],
      due_soon: [],
    };
    for (const rental of this.unreturned.rentals) {
      const severity = getOverdueSeverity(rental);
      if (severity) categorized[severity].push(rental);
    }
    return categorized;
  }

  get totalOverdue() {
    const c = this.categorizedRentals;
    return c.severely_critical.length + c.critical.length + c.overdue.length;
  }

  get showSpinner() {
    return this.loading && this.totalOverdue === 0;
  }

  get isEmpty() {
    const c = this.categorizedRentals;
    return (
      this.totalOverdue === 0 &&
      c.due_today.length === 0 &&
      c.due_soon.length === 0
    );
  }

  get sections() {
    const c = this.categorizedRentals;
    const level = (days: string) =>
      this.intl.t('overdue.section.level-description', { days });
    return [
      {
        variant: 'severely_critical' as const,
        title: this.intl.t('overdue.section.severely-critical'),
        description: level(OVERDUE_LEVEL_DAYS.severely_critical),
        rentals: c.severely_critical,
      },
      {
        variant: 'critical' as const,
        title: this.intl.t('overdue.section.critical'),
        description: level(OVERDUE_LEVEL_DAYS.critical),
        rentals: c.critical,
      },
      {
        variant: 'overdue' as const,
        title: this.intl.t('overdue.section.overdue'),
        description: level(OVERDUE_LEVEL_DAYS.overdue),
        rentals: c.overdue,
      },
      {
        variant: 'due_today' as const,
        title: this.intl.t('overdue.section.due-today'),
        description: this.intl.t('overdue.section.due-today-description'),
        rentals: c.due_today,
      },
      {
        variant: 'due_soon' as const,
        title: this.intl.t('overdue.section.due-soon'),
        description: this.intl.t('overdue.section.due-soon-description'),
        rentals: c.due_soon,
      },
    ];
  }

  get lastRefreshText() {
    return this.lastRefresh.toLocaleTimeString(currentLocale());
  }

  get refreshIconClass() {
    return cn('h-4 w-4 mr-2', this.loading && 'animate-spin');
  }

  loadRentals = async () => {
    this.refreshing = true;
    await this.unreturned.load();
    if (isDestroying(this) || isDestroyed(this)) return;
    this.refreshing = false;
    this.lastRefresh = new Date();
  };

  handleRefresh = () => {
    void this.loadRentals();
    this.toast.success(this.intl.t('overdue.refreshed'));
  };

  <template>
    <div class="container mx-auto p-6 space-y-6">
      <div class="flex items-center justify-between">
        <div>
          <h1 class="text-3xl font-bold tracking-tight flex items-center gap-2">
            <AlertCircleIcon class="h-8 w-8 text-red-500" />
            {{t "overdue.title"}}
          </h1>
          <p class="text-muted-foreground mt-1">
            {{t "overdue.subtitle"}}
          </p>
        </div>
        <div class="flex items-center gap-2">
          <span class="text-sm text-muted-foreground">
            {{t "overdue.last-refresh" time=this.lastRefreshText}}
          </span>
          <Button
            @variant="outline"
            @size="sm"
            @disabled={{this.loading}}
            {{on "click" this.handleRefresh}}
          >
            <RefreshCwIcon class={{this.refreshIconClass}} />
            {{t "overdue.refresh"}}
          </Button>
        </div>
      </div>

      {{#if this.showSpinner}}
        <div class="flex items-center justify-center h-64">
          <div class="flex flex-col items-center gap-4">
            <div
              class="h-8 w-8 animate-spin border-4 border-primary border-t-transparent rounded-full"
            ></div>
            <p class="text-sm text-muted-foreground">{{t "overdue.loading"}}</p>
          </div>
        </div>
      {{else}}
        <div class="space-y-6">
          <OverdueStatsCards @categorizedRentals={{this.categorizedRentals}} />

          {{#each this.sections key="variant" as |section|}}
            <OverdueSection
              @title={{section.title}}
              @description={{section.description}}
              @rentals={{section.rentals}}
              @variant={{section.variant}}
              @onRentalUpdated={{this.loadRentals}}
            />
          {{/each}}

          {{#if this.isEmpty}}
            <Card @class="p-12">
              <div class="text-center">
                <div class="text-6xl mb-4">🎉</div>
                <h3 class="text-xl font-semibold mb-2">{{t
                    "overdue.empty.title"
                  }}</h3>
                <p class="text-muted-foreground">
                  {{t "overdue.empty.description"}}
                </p>
              </div>
            </Card>
          {{/if}}
        </div>
      {{/if}}
    </div>
  </template>
}
