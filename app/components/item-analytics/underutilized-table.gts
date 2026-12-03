/**
 * Underutilized Items Table
 * Shows items with low utilization or idle status
 */
import Component from '@glimmer/component';
import { t } from 'ember-intl';
import { Badge } from '@/components/ui/badge';
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card';
import { getCategoryLabel } from '@/lib/constants/categories';
import type { ItemAnalytics } from '@/lib/utils/item-stats';
import AlertTriangleIcon from '~icons/lucide/triangle-alert';

export interface UnderutilizedTableSignature {
  Args: {
    /** Analytics of every item */
    items: ItemAnalytics[];
  };
}

function recommendation(item: ItemAnalytics, isIdle: boolean) {
  const key = 'item-analytics.underutilized.recommendation';
  if (item.days_in_inventory < 30) return { key: `${key}.too-new`, class: '' };
  if (isIdle && item.total_rentals === 0)
    return { key: `${key}.delist`, class: 'text-red-600' };
  if (isIdle) return { key: `${key}.remarket`, class: 'text-orange-600' };
  if (item.utilization_rate < 10)
    return { key: `${key}.check-demand`, class: 'text-orange-600' };
  return { key: `${key}.watch`, class: '' };
}

export class UnderutilizedTable extends Component<UnderutilizedTableSignature> {
  get rows() {
    return this.args.items
      .filter(
        (item) =>
          item.performance_category === 'low' ||
          item.performance_category === 'idle' ||
          item.utilization_rate < 20,
      )
      .sort((a, b) => a.utilization_rate - b.utilization_rate)
      .slice(0, 10)
      .map((item) => {
        const isIdle = item.performance_category === 'idle';
        const days = item.days_since_last_rental;
        return {
          item,
          isIdle,
          iid: String(item.iid).padStart(4, '0'),
          categories: item.category.slice(0, 2).map(getCategoryLabel),
          utilization: item.utilization_rate.toFixed(1),
          utilizationClass:
            item.utilization_rate < 10
              ? 'text-red-600'
              : item.utilization_rate < 20
                ? 'text-orange-600'
                : 'text-muted-foreground',
          daysSinceLastRental: days === null ? null : String(days),
          lastRentalClass:
            days !== null && days > 90
              ? 'text-red-600 font-semibold'
              : 'text-muted-foreground',
          recommendation: recommendation(item, isIdle),
        };
      });
  }

  <template>
    <Card>
      <CardHeader>
        <CardTitle @class="flex items-center gap-2">
          <AlertTriangleIcon class="h-5 w-5 text-orange-500" />
          <span>{{t "item-analytics.underutilized.title"}}</span>
        </CardTitle>
        <CardDescription>
          {{t "item-analytics.underutilized.description"}}
        </CardDescription>
      </CardHeader>
      <CardContent>
        {{#if this.rows.length}}
          <div class="overflow-x-auto">
            <table class="w-full">
              <thead>
                <tr class="border-b text-sm text-muted-foreground">
                  <th class="text-left py-3 px-4">{{t
                      "item-analytics.underutilized.column.item"
                    }}</th>
                  <th class="text-left py-3 px-4">{{t
                      "item-analytics.underutilized.column.category"
                    }}</th>
                  <th class="text-center py-3 px-4">{{t
                      "item-analytics.underutilized.column.rentals"
                    }}</th>
                  <th class="text-center py-3 px-4">{{t
                      "item-analytics.underutilized.column.utilization"
                    }}</th>
                  <th class="text-center py-3 px-4">{{t
                      "item-analytics.underutilized.column.last-rented"
                    }}</th>
                  <th class="text-center py-3 px-4">{{t
                      "item-analytics.underutilized.column.status"
                    }}</th>
                  <th class="text-left py-3 px-4">{{t
                      "item-analytics.underutilized.column.recommendation"
                    }}</th>
                </tr>
              </thead>
              <tbody>
                {{#each this.rows key="item.id" as |row|}}
                  <tr class="border-b last:border-0 hover:bg-muted/50">
                    <td class="py-3 px-4">
                      <div class="flex flex-col">
                        <span class="font-medium">{{row.item.name}}</span>
                        <span
                          class="text-xs text-muted-foreground font-mono"
                        >{{row.iid}}</span>
                      </div>
                    </td>
                    <td class="py-3 px-4">
                      <div class="flex flex-wrap gap-1">
                        {{#each row.categories as |category|}}
                          <Badge @variant="outline" @class="text-xs">
                            {{category}}
                          </Badge>
                        {{/each}}
                      </div>
                    </td>
                    <td class="py-3 px-4 text-center">
                      {{row.item.total_rentals}}
                    </td>
                    <td class="py-3 px-4 text-center">
                      <div class="flex flex-col items-center">
                        <span
                          class="font-medium {{row.utilizationClass}}"
                        >{{row.utilization}}%</span>
                      </div>
                    </td>
                    <td class="py-3 px-4 text-center">
                      {{#if row.daysSinceLastRental}}
                        <span class="text-sm {{row.lastRentalClass}}">
                          {{t
                            "item-analytics.underutilized.days-ago"
                            days=row.daysSinceLastRental
                          }}
                        </span>
                      {{else}}
                        <span class="text-sm text-muted-foreground">{{t
                            "item-analytics.underutilized.never"
                          }}</span>
                      {{/if}}
                    </td>
                    <td class="py-3 px-4 text-center">
                      <Badge
                        @variant={{if row.isIdle "destructive" "outline"}}
                        @class="text-xs"
                      >
                        {{#if row.isIdle}}
                          {{t "item-analytics.underutilized.idle"}}
                        {{else}}
                          {{t "item-analytics.underutilized.low"}}
                        {{/if}}
                      </Badge>
                    </td>
                    <td class="py-3 px-4 text-sm text-muted-foreground">
                      <span class={{row.recommendation.class}}>{{t
                          row.recommendation.key
                        }}</span>
                    </td>
                  </tr>
                {{/each}}
              </tbody>
            </table>
          </div>
        {{else}}
          <div class="text-center py-8">
            <p class="text-sm text-muted-foreground mb-2">
              {{t "item-analytics.underutilized.empty"}}
            </p>
            <p class="text-xs text-muted-foreground">
              {{t "item-analytics.underutilized.empty-hint"}}
            </p>
          </div>
        {{/if}}
      </CardContent>
    </Card>
  </template>
}
