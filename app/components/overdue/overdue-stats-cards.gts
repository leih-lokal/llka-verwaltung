/**
 * Overdue Stats Cards
 * Displays operational metrics for overdue management
 */
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { modifier } from 'ember-modifier';
import { t } from 'ember-intl';
import { gt, eq, and } from 'ember-truth-helpers';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { collections, pb } from '@/lib/pocketbase/client';
import { dateToLocalString } from '@/lib/utils/formatting';
import type { OverdueSeverity } from '@/lib/utils/overdue';
import type { Rental, RentalExpanded } from '@/types';
import { differenceInDays, parseISO, subDays } from 'date-fns';
import AlertCircleIcon from '~icons/lucide/circle-alert';
import ClockIcon from '~icons/lucide/clock';
import PercentIcon from '~icons/lucide/percent';
import TrendingDownIcon from '~icons/lucide/trending-down';

export interface OverdueStatsCardsSignature {
  Args: {
    /** Unreturned rentals grouped by severity */
    categorizedRentals: Record<OverdueSeverity, RentalExpanded[]>;
  };
}

const add = (a: number, b: number) => a + b;

export class OverdueStatsCards extends Component<OverdueStatsCardsSignature> {
  @tracked onTimeRate: number | null = null;

  private loadId = 0;

  private get gone() {
    return isDestroying(this) || isDestroyed(this);
  }

  // Runs again whenever the overdue lists change
  reloadOnTimeRate = modifier<{
    Element: HTMLElement;
    Args: { Positional: [unknown] };
  }>(() => {
    void this.loadOnTimeRate();
  });

  private loadOnTimeRate = async () => {
    const loadId = ++this.loadId;
    try {
      // returned_on is date-only; compare as a local date string ("YYYY-MM-DD")
      const thirtyDaysAgo = dateToLocalString(subDays(new Date(), 30));
      const rentals = await collections.rentals().getFullList<Rental>({
        filter: pb.filter('returned_on >= {:since}', { since: thirtyDaysAgo }),
        fields: 'returned_on,expected_on',
      });
      if (this.gone || loadId !== this.loadId) return;

      if (rentals.length === 0) {
        this.onTimeRate = null;
        return;
      }

      const onTime = rentals.filter((r) => {
        if (!r.returned_on || !r.expected_on) return false;
        return parseISO(r.returned_on) <= parseISO(r.expected_on);
      }).length;

      this.onTimeRate = (onTime / rentals.length) * 100;
    } catch (err) {
      if (this.gone || loadId !== this.loadId) return;
      console.error('Error calculating on-time rate:', err);
      this.onTimeRate = null;
    }
  };

  get severelyCritical() {
    return this.args.categorizedRentals.severely_critical.length;
  }

  get totalOverdue() {
    const c = this.args.categorizedRentals;
    return c.severely_critical.length + c.critical.length + c.overdue.length;
  }

  get avgDaysOverdue() {
    const c = this.args.categorizedRentals;
    const allOverdue = [...c.severely_critical, ...c.critical, ...c.overdue];
    if (allOverdue.length === 0) return 0;
    const now = new Date();
    const totalDays = allOverdue.reduce((sum, rental) => {
      const days = differenceInDays(now, parseISO(rental.expected_on));
      return sum + Math.max(0, days);
    }, 0);
    return Math.round(totalDays / allOverdue.length);
  }

  get onTimeRateText() {
    return this.onTimeRate !== null ? `${this.onTimeRate.toFixed(0)}%` : '—';
  }

  get dueToday() {
    return this.args.categorizedRentals.due_today.length;
  }

  get dueSoon() {
    return this.args.categorizedRentals.due_soon.length;
  }

  <template>
    <div
      class="grid gap-4 md:grid-cols-2 lg:grid-cols-4"
      {{this.reloadOnTimeRate @categorizedRentals}}
    >
      <Card>
        <CardHeader
          @class="flex flex-row items-center justify-between space-y-0 pb-2"
        >
          <CardTitle @class="text-sm font-medium">{{t
              "overdue.stats.total"
            }}</CardTitle>
          <AlertCircleIcon class="h-4 w-4 text-red-500" />
        </CardHeader>
        <CardContent>
          <div
            class="text-2xl font-bold text-red-600"
          >{{this.totalOverdue}}</div>
          <p class="text-xs text-muted-foreground mt-1">
            {{#if (gt this.severelyCritical 0)}}
              <span class="text-red-600 font-semibold">
                {{t
                  "overdue.stats.severely-critical"
                  count=this.severelyCritical
                }}
              </span>
            {{/if}}
            {{#if (and (eq this.severelyCritical 0) (gt this.totalOverdue 0))}}
              <span>{{t "overdue.stats.no-extreme"}}</span>
            {{/if}}
            {{#if (eq this.totalOverdue 0)}}
              <span class="text-green-600">{{t "overdue.stats.all-good"}}</span>
            {{/if}}
          </p>
        </CardContent>
      </Card>

      <Card>
        <CardHeader
          @class="flex flex-row items-center justify-between space-y-0 pb-2"
        >
          <CardTitle @class="text-sm font-medium">{{t
              "overdue.stats.on-time"
            }}</CardTitle>
          <PercentIcon class="h-4 w-4 text-muted-foreground" />
        </CardHeader>
        <CardContent>
          <div class="text-2xl font-bold">{{this.onTimeRateText}}</div>
          <p class="text-xs text-muted-foreground mt-1">
            {{t "overdue.stats.last-30-days"}}
          </p>
        </CardContent>
      </Card>

      <Card>
        <CardHeader
          @class="flex flex-row items-center justify-between space-y-0 pb-2"
        >
          <CardTitle @class="text-sm font-medium">{{t
              "overdue.stats.avg-days"
            }}</CardTitle>
          <ClockIcon class="h-4 w-4 text-muted-foreground" />
        </CardHeader>
        <CardContent>
          <div class="text-2xl font-bold">
            {{if (gt this.totalOverdue 0) this.avgDaysOverdue "0"}}
          </div>
          <p class="text-xs text-muted-foreground mt-1">
            {{t "overdue.stats.average"}}
          </p>
        </CardContent>
      </Card>

      <Card>
        <CardHeader
          @class="flex flex-row items-center justify-between space-y-0 pb-2"
        >
          <CardTitle @class="text-sm font-medium">{{t
              "overdue.stats.due-today-soon"
            }}</CardTitle>
          <TrendingDownIcon class="h-4 w-4 text-muted-foreground" />
        </CardHeader>
        <CardContent>
          <div class="text-2xl font-bold">{{add
              this.dueToday
              this.dueSoon
            }}</div>
          <p class="text-xs text-muted-foreground mt-1">
            {{t
              "overdue.stats.due-split"
              today=this.dueToday
              soon=this.dueSoon
            }}
          </p>
        </CardContent>
      </Card>
    </div>
  </template>
}
