/**
 * Overdue Rentals Alert Widget
 * Shows critical alert with breakdown of overdue rentals by severity
 */
import Component from '@glimmer/component';
import { LinkTo } from '@ember/routing';
import { eq } from 'ember-truth-helpers';
import { Button } from '@/components/ui/button';
import { UnreturnedRentals } from '@/lib/dashboard/unreturned-rentals';
import { calculateOverdueBreakdown } from '@/lib/utils/dashboard-metrics';
import { OVERDUE_LEVEL_DAYS } from '@/lib/utils/overdue';
import AlertCircle from '~icons/lucide/circle-alert';
import ExternalLink from '~icons/lucide/external-link';

export class OverdueAlertSection extends Component {
  unreturned = new UnreturnedRentals(this);

  get breakdown() {
    return calculateOverdueBreakdown(this.unreturned.rentals);
  }

  <template>
    {{#if this.unreturned.loading}}
      <p class="text-sm text-muted-foreground">Lädt...</p>
    {{else if (eq this.breakdown.total 0)}}
      <div class="flex flex-col items-center justify-center py-8 text-center">
        <div
          class="w-12 h-12 rounded-full bg-green-100 flex items-center justify-center mb-3"
        >
          <svg
            class="w-6 h-6 text-green-600"
            fill="none"
            stroke="currentColor"
            viewBox="0 0 24 24"
          >
            <path
              stroke-linecap="round"
              stroke-linejoin="round"
              stroke-width="2"
              d="M5 13l4 4L19 7"
            />
          </svg>
        </div>
        <p class="text-sm font-medium text-green-700">
          Keine überfälligen Ausleihen
        </p>
        <p class="text-xs text-muted-foreground mt-1">
          Alle Ausleihen sind im Zeitplan
        </p>
      </div>
    {{else}}
      <div class="space-y-4">
        <div class="bg-red-50 border-2 border-red-300 rounded-lg p-4">
          <div class="flex items-center gap-3">
            <AlertCircle class="h-8 w-8 text-red-600" />
            <div class="flex-1">
              <h3 class="text-2xl font-bold text-red-700">
                {{this.breakdown.total}}
              </h3>
              <p class="text-sm text-red-600">
                {{if
                  (eq this.breakdown.total 1)
                  "Überfällige Ausleihe"
                  "Überfällige Ausleihen"
                }}
              </p>
            </div>
          </div>
        </div>

        <div class="grid grid-cols-3 gap-2">
          <div
            class="bg-orange-50 border border-orange-200 rounded p-3 text-center"
          >
            <div class="text-xl font-bold text-orange-700">
              {{this.breakdown.overdue}}
            </div>
            <div
              class="text-xs text-orange-600 mt-1"
            >{{OVERDUE_LEVEL_DAYS.overdue}}</div>
          </div>

          <div class="bg-red-50 border border-red-200 rounded p-3 text-center">
            <div class="text-xl font-bold text-red-700">
              {{this.breakdown.critical}}
            </div>
            <div
              class="text-xs text-red-600 mt-1"
            >{{OVERDUE_LEVEL_DAYS.critical}}</div>
          </div>

          <div class="bg-red-100 border border-red-400 rounded p-3 text-center">
            <div class="text-xl font-bold text-red-800">
              {{this.breakdown.severely_critical}}
            </div>
            <div
              class="text-xs text-red-700 mt-1"
            >{{OVERDUE_LEVEL_DAYS.severely_critical}}</div>
          </div>
        </div>

        <Button
          @asChild={{true}}
          @variant="outline"
          @class="w-full"
          @size="sm"
          as |b|
        >
          <LinkTo @route="overdue" class={{b.classes}}>
            <ExternalLink class="h-4 w-4 mr-2" />
            Details anzeigen
          </LinkTo>
        </Button>
      </div>
    {{/if}}
  </template>
}
