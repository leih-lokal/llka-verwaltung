/**
 * Analytics Overview Cards
 * Displays high-level aggregate metrics
 */
import Component from '@glimmer/component';
import { t } from 'ember-intl';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { getCategoryLabel } from '@/lib/constants/categories';
import type { AggregateAnalytics } from '@/lib/utils/item-stats';
import BoxIcon from '~icons/lucide/box';
import ClipboardListIcon from '~icons/lucide/clipboard-list';
import PackageIcon from '~icons/lucide/package';
import StarIcon from '~icons/lucide/star';
import TrendingUpIcon from '~icons/lucide/trending-up';
import { currentLocale } from '@/lib/i18n';

export interface AnalyticsOverviewSignature {
  Args: {
    /** Aggregate figures over all items */
    analytics: AggregateAnalytics;
  };
}

export class AnalyticsOverview extends Component<AnalyticsOverviewSignature> {
  get inStockPercent() {
    const { items_in_stock, total_items } = this.args.analytics;
    return ((items_in_stock / total_items) * 100).toFixed(0);
  }

  get totalRentals() {
    return this.args.analytics.total_rentals.toLocaleString(currentLocale());
  }

  get averageUtilization() {
    return this.args.analytics.average_utilization.toFixed(1);
  }

  get popularCategory() {
    const category = this.args.analytics.most_popular_category;
    return category ? getCategoryLabel(category) : null;
  }

  get popularCategoryRentals() {
    const { most_popular_category, category_rentals } = this.args.analytics;
    return most_popular_category
      ? String(category_rentals[most_popular_category])
      : '';
  }

  <template>
    <div class="grid gap-4 md:grid-cols-2 lg:grid-cols-5">
      <Card>
        <CardHeader
          @class="flex flex-row items-center justify-between space-y-0 pb-2"
        >
          <CardTitle @class="text-sm font-medium">{{t
              "item-analytics.overview.total-items"
            }}</CardTitle>
          <PackageIcon class="h-4 w-4 text-muted-foreground" />
        </CardHeader>
        <CardContent>
          <div class="text-2xl font-bold">{{@analytics.total_items}}</div>
          <p class="text-xs text-muted-foreground">
            {{t "item-analytics.overview.in-stock"}}
          </p>
        </CardContent>
      </Card>

      <Card>
        <CardHeader
          @class="flex flex-row items-center justify-between space-y-0 pb-2"
        >
          <CardTitle @class="text-sm font-medium">{{t
              "item-analytics.overview.available"
            }}</CardTitle>
          <BoxIcon class="h-4 w-4 text-muted-foreground" />
        </CardHeader>
        <CardContent>
          <div class="text-2xl font-bold">{{@analytics.items_in_stock}}</div>
          <p class="text-xs text-muted-foreground">
            {{t
              "item-analytics.overview.in-stock-percent"
              percent=this.inStockPercent
            }}
          </p>
        </CardContent>
      </Card>

      <Card>
        <CardHeader
          @class="flex flex-row items-center justify-between space-y-0 pb-2"
        >
          <CardTitle @class="text-sm font-medium">{{t
              "item-analytics.overview.total-rentals"
            }}</CardTitle>
          <ClipboardListIcon class="h-4 w-4 text-muted-foreground" />
        </CardHeader>
        <CardContent>
          <div class="text-2xl font-bold">{{this.totalRentals}}</div>
          <p class="text-xs text-muted-foreground">
            {{t "item-analytics.overview.all-time"}}
          </p>
        </CardContent>
      </Card>

      <Card>
        <CardHeader
          @class="flex flex-row items-center justify-between space-y-0 pb-2"
        >
          <CardTitle @class="text-sm font-medium">{{t
              "item-analytics.overview.avg-utilization"
            }}</CardTitle>
          <TrendingUpIcon class="h-4 w-4 text-muted-foreground" />
        </CardHeader>
        <CardContent>
          <div class="text-2xl font-bold">{{this.averageUtilization}}%</div>
          <p class="text-xs text-muted-foreground">
            {{t "item-analytics.overview.avg-utilization-hint"}}
          </p>
        </CardContent>
      </Card>

      <Card>
        <CardHeader
          @class="flex flex-row items-center justify-between space-y-0 pb-2"
        >
          <CardTitle @class="text-sm font-medium">{{t
              "item-analytics.overview.popular-category"
            }}</CardTitle>
          <StarIcon class="h-4 w-4 text-muted-foreground" />
        </CardHeader>
        <CardContent>
          <div class="text-2xl font-bold truncate">
            {{if this.popularCategory this.popularCategory "—"}}
          </div>
          <p class="text-xs text-muted-foreground">
            {{#if this.popularCategory}}
              {{t
                "item-analytics.overview.category-rentals"
                count=this.popularCategoryRentals
              }}
            {{else}}
              {{t "item-analytics.overview.no-data"}}
            {{/if}}
          </p>
        </CardContent>
      </Card>
    </div>
  </template>
}
