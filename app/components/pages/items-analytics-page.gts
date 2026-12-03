/**
 * Item Analytics Dashboard
 * Provides comprehensive performance metrics and insights for inventory management
 */
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import { type Registry as Services, service } from '@ember/service';
import { t } from 'ember-intl';
import { AnalyticsOverview } from '@/components/item-analytics/analytics-overview';
import { CategoryPerformance } from '@/components/item-analytics/category-performance';
import { TopPerformersTable } from '@/components/item-analytics/top-performers-table';
import { UnderutilizedTable } from '@/components/item-analytics/underutilized-table';
import { Button } from '@/components/ui/button';
import { Card, CardContent } from '@/components/ui/card';
import { collections } from '@/lib/pocketbase/client';
import { cn } from '@/lib/utils';
import {
  calculateAggregateAnalytics,
  calculateItemAnalytics,
  type AggregateAnalytics,
  type ItemAnalytics,
} from '@/lib/utils/item-stats';
import type ToastService from '@/services/toast';
import type { Item, Rental } from '@/types';
import PackageIcon from '~icons/lucide/package';
import RefreshCwIcon from '~icons/lucide/refresh-cw';
import { currentLocale } from '@/lib/i18n';

export class ItemsAnalyticsPage extends Component {
  @service declare intl: Services['intl'];
  @service declare toast: ToastService;

  @tracked loading = true;
  @tracked itemsAnalytics: ItemAnalytics[] = [];
  @tracked aggregateAnalytics: AggregateAnalytics | null = null;
  @tracked lastRefresh = new Date();

  constructor(owner: Owner, args: object) {
    super(owner, args);
    void this.loadAnalytics();
  }

  private get gone() {
    return isDestroying(this) || isDestroyed(this);
  }

  get showSpinner() {
    return this.loading && !this.aggregateAnalytics;
  }

  get lastRefreshText() {
    return this.lastRefresh.toLocaleTimeString(currentLocale());
  }

  get refreshIconClass() {
    return cn('h-4 w-4 mr-2', this.loading && 'animate-spin');
  }

  loadAnalytics = async () => {
    try {
      this.loading = true;
      // All items (excluding soft-deleted) and all rentals in parallel
      const [items, rentals] = await Promise.all([
        collections.items().getFullList<Item>({
          filter: 'status != "deleted"',
          fields: 'id,iid,name,category,status,added_on,copies',
        }),
        collections.rentals().getFullList<Rental>({
          fields: 'id,items,rented_on,returned_on',
        }),
      ]);
      if (this.gone) return;
      const analytics = calculateItemAnalytics(items, rentals);
      this.itemsAnalytics = analytics;
      this.aggregateAnalytics = calculateAggregateAnalytics(analytics);
      this.lastRefresh = new Date();
    } catch (error) {
      if (this.gone) return;
      console.error('Failed to load analytics:', error);
      this.toast.error(
        (error instanceof Error && error.message) ||
          this.intl.t('item-analytics.load-error'),
      );
    } finally {
      if (!this.gone) this.loading = false;
    }
  };

  handleRefresh = () => {
    void this.loadAnalytics();
    this.toast.success(this.intl.t('item-analytics.refreshed'));
  };

  <template>
    <div class="container mx-auto p-6 space-y-6">
      <div class="flex items-center justify-between">
        <div>
          <h1 class="text-3xl font-bold tracking-tight">{{t
              "item-analytics.title"
            }}</h1>
          <p class="text-muted-foreground mt-1">
            {{t "item-analytics.subtitle"}}
          </p>
        </div>
        <div class="flex items-center gap-2">
          <span class="text-sm text-muted-foreground">
            {{t "item-analytics.last-refresh" time=this.lastRefreshText}}
          </span>
          <Button
            @variant="outline"
            @size="sm"
            @disabled={{this.loading}}
            {{on "click" this.handleRefresh}}
          >
            <RefreshCwIcon class={{this.refreshIconClass}} />
            {{t "item-analytics.refresh"}}
          </Button>
        </div>
      </div>

      {{#if this.showSpinner}}
        <div class="flex items-center justify-center h-64">
          <div class="flex flex-col items-center gap-4">
            <div
              class="h-8 w-8 animate-spin border-4 border-primary border-t-transparent rounded-full"
            ></div>
            <p class="text-sm text-muted-foreground">{{t
                "item-analytics.loading"
              }}</p>
          </div>
        </div>
      {{else if this.aggregateAnalytics}}
        <div class="space-y-8">
          <AnalyticsOverview @analytics={{this.aggregateAnalytics}} />
          <TopPerformersTable @items={{this.itemsAnalytics}} />
          <UnderutilizedTable @items={{this.itemsAnalytics}} />
          <CategoryPerformance @analytics={{this.aggregateAnalytics}} />
        </div>
      {{else}}
        <Card>
          <CardContent @class="flex flex-col items-center justify-center h-64">
            <PackageIcon class="h-12 w-12 text-muted-foreground mb-4" />
            <p class="text-muted-foreground">{{t "item-analytics.no-data"}}</p>
            <Button
              @variant="outline"
              @size="sm"
              @class="mt-4"
              {{on "click" this.handleRefresh}}
            >
              {{t "item-analytics.retry"}}
            </Button>
          </CardContent>
        </Card>
      {{/if}}
    </div>
  </template>
}
