/**
 * Top Performers Table
 * Shows items with highest rental counts and utilization
 */
import Component from '@glimmer/component';
import { htmlSafe } from '@ember/template';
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
import TrophyIcon from '~icons/lucide/trophy';

export interface TopPerformersTableSignature {
  Args: {
    /** Analytics of every item */
    items: ItemAnalytics[];
  };
}

const MEDALS = ['🥇', '🥈', '🥉'];

const BADGE_VARIANTS = {
  high: 'default',
  medium: 'secondary',
  low: 'outline',
  idle: 'outline',
} as const;

const PERFORMANCE_KEYS = {
  high: 'item-analytics.top.performance.high',
  medium: 'item-analytics.top.performance.medium',
  low: 'item-analytics.top.performance.low',
  idle: 'item-analytics.top.performance.low',
} as const;

export class TopPerformersTable extends Component<TopPerformersTableSignature> {
  get rows() {
    return [...this.args.items]
      .sort((a, b) => b.total_rentals - a.total_rentals)
      .slice(0, 10)
      .map((item, index) => ({
        item,
        medal: MEDALS[index],
        rank: `#${index + 1}`,
        iid: String(item.iid).padStart(4, '0'),
        categories: item.category.slice(0, 2).map(getCategoryLabel),
        moreCategories:
          item.category.length > 2 ? `+${item.category.length - 2}` : null,
        utilization: item.utilization_rate.toFixed(1),
        barClass:
          item.utilization_rate > 50
            ? 'bg-green-500'
            : item.utilization_rate > 20
              ? 'bg-yellow-500'
              : 'bg-red-500',
        barStyle: htmlSafe(`width: ${Math.min(100, item.utilization_rate)}%`),
        frequency: item.rental_frequency.toFixed(1),
        badgeVariant: BADGE_VARIANTS[item.performance_category],
        performanceKey: PERFORMANCE_KEYS[item.performance_category],
      }));
  }

  <template>
    <Card>
      <CardHeader>
        <CardTitle @class="flex items-center gap-2">
          <TrophyIcon class="h-5 w-5 text-yellow-500" />
          <span>{{t "item-analytics.top.title"}}</span>
        </CardTitle>
        <CardDescription>
          {{t "item-analytics.top.description"}}
        </CardDescription>
      </CardHeader>
      <CardContent>
        {{#if this.rows.length}}
          <div class="overflow-x-auto">
            <table class="w-full">
              <thead>
                <tr class="border-b text-sm text-muted-foreground">
                  <th class="text-left py-3 px-4">{{t
                      "item-analytics.top.column.rank"
                    }}</th>
                  <th class="text-left py-3 px-4">{{t
                      "item-analytics.top.column.item"
                    }}</th>
                  <th class="text-left py-3 px-4">{{t
                      "item-analytics.top.column.category"
                    }}</th>
                  <th class="text-center py-3 px-4">{{t
                      "item-analytics.top.column.rentals"
                    }}</th>
                  <th class="text-center py-3 px-4">{{t
                      "item-analytics.top.column.utilization"
                    }}</th>
                  <th class="text-center py-3 px-4">{{t
                      "item-analytics.top.column.frequency"
                    }}</th>
                  <th class="text-center py-3 px-4">{{t
                      "item-analytics.top.column.performance"
                    }}</th>
                </tr>
              </thead>
              <tbody>
                {{#each this.rows key="item.id" as |row|}}
                  <tr class="border-b last:border-0 hover:bg-muted/50">
                    <td class="py-3 px-4">
                      <div class="flex items-center gap-2">
                        {{#if row.medal}}
                          <span class="text-lg">{{row.medal}}</span>
                        {{else}}
                          <span
                            class="text-muted-foreground"
                          >{{row.rank}}</span>
                        {{/if}}
                      </div>
                    </td>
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
                        {{#if row.moreCategories}}
                          <Badge @variant="outline" @class="text-xs">
                            {{row.moreCategories}}
                          </Badge>
                        {{/if}}
                      </div>
                    </td>
                    <td class="py-3 px-4 text-center font-semibold">
                      {{row.item.total_rentals}}
                    </td>
                    <td class="py-3 px-4 text-center">
                      <div class="flex flex-col items-center">
                        <span class="font-medium">{{row.utilization}}%</span>
                        <div class="w-16 bg-muted rounded-full h-1.5 mt-1">
                          <div
                            class="h-1.5 rounded-full {{row.barClass}}"
                            style={{row.barStyle}}
                          ></div>
                        </div>
                      </div>
                    </td>
                    <td class="py-3 px-4 text-center">
                      <span class="text-sm">{{t
                          "item-analytics.top.per-year"
                          value=row.frequency
                        }}</span>
                    </td>
                    <td class="py-3 px-4 text-center">
                      <Badge @variant={{row.badgeVariant}} @class="text-xs">
                        {{t row.performanceKey}}
                      </Badge>
                    </td>
                  </tr>
                {{/each}}
              </tbody>
            </table>
          </div>
        {{else}}
          <p class="text-sm text-muted-foreground text-center py-8">
            {{t "item-analytics.no-data"}}
          </p>
        {{/if}}
      </CardContent>
    </Card>
  </template>
}
