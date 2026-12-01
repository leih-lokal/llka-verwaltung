/**
 * Active rentals section showing overdue and due today rentals
 */
import Component from '@glimmer/component';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { LinkTo } from '@ember/routing';
import { eq, gt } from 'ember-truth-helpers';
import type { TOC } from '@ember/component/template-only';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { itemsSummary } from '@/lib/dashboard/queries';
import { UnreturnedRentals } from '@/lib/dashboard/unreturned-rentals';
import {
  calculateRentalStatus,
  formatDate,
  formatFullName,
} from '@/lib/utils/formatting';
import type { RentalExpanded } from '@/types';
import { RentalStatus } from '@/types';
import AlertCircle from '~icons/lucide/circle-alert';
import Clock from '~icons/lucide/clock';
import ExternalLink from '~icons/lucide/external-link';

type Variant = 'overdue' | 'duetoday' | 'active';

const customerName = (rental: RentalExpanded) =>
  rental.expand?.customer
    ? formatFullName(
        rental.expand.customer.firstname,
        rental.expand.customer.lastname,
      )
    : 'Unbekannt';

const itemsText = (rental: RentalExpanded) =>
  itemsSummary(rental.expand?.items?.[0], rental.items?.length || 0);

const openLabel = (rental: RentalExpanded) =>
  `Ausleihe öffnen: ${customerName(rental)}, ${itemsText(rental)}`;

const boxClass = (variant: Variant) =>
  `p-2 rounded-lg border ${
    variant === 'overdue'
      ? 'bg-red-50 border-red-200'
      : variant === 'duetoday'
        ? 'bg-yellow-50 border-yellow-200'
        : 'bg-muted/50'
  }`;

const RentalItem: TOC<{
  Args: {
    rental: RentalExpanded;
    variant: Variant;
    onOpen: (rental: RentalExpanded) => void;
  };
}> = <template>
  <div class={{boxClass @variant}}>
    <div class="flex items-start justify-between gap-1.5">
      <div class="flex-1 min-w-0">
        <div class="flex items-center gap-1.5 mb-0.5">
          <span class="font-medium text-sm truncate">
            {{customerName @rental}}
          </span>
          {{#if (eq @variant "overdue")}}
            <Badge @variant="destructive" @class="text-[10px] px-1.5 py-0">
              Überfällig
            </Badge>
          {{/if}}
          {{#if (eq @variant "duetoday")}}
            <Badge
              @variant="outline"
              @class="text-[10px] px-1.5 py-0 border-yellow-600 text-yellow-800"
            >
              Heute fällig
            </Badge>
          {{/if}}
        </div>
        <p class="text-xs text-muted-foreground truncate">
          {{itemsText @rental}}
          • Rückgabe:
          {{formatDate @rental.expected_on}}
        </p>
      </div>
      <Button
        @size="sm"
        @variant="ghost"
        @class="shrink-0 h-8 w-8 p-0"
        aria-label={{openLabel @rental}}
        title="Ausleihe öffnen"
        {{on "click" (fn @onOpen @rental)}}
      >
        <ExternalLink class="h-3 w-3" aria-hidden="true" />
      </Button>
    </div>
  </div>
</template>;

export interface ActiveRentalsSectionSignature {
  Args: {
    /** Opens the rental in the rental sheet */
    onOpenRental: (rental: RentalExpanded) => void;
  };
}

export class ActiveRentalsSection extends Component<ActiveRentalsSectionSignature> {
  unreturned = new UnreturnedRentals(this);

  // Categorize rentals by status (the list is ordered by expected_on)
  get groups() {
    const overdue: RentalExpanded[] = [];
    const dueToday: RentalExpanded[] = [];
    const active: RentalExpanded[] = [];

    this.unreturned.rentals.forEach((rental) => {
      const status = calculateRentalStatus(rental);

      if (status === RentalStatus.Overdue) {
        overdue.push(rental);
      } else if (status === RentalStatus.DueToday) {
        dueToday.push(rental);
      } else {
        active.push(rental);
      }
    });

    return {
      overdue,
      dueToday,
      active,
      activeShown: active.slice(0, 10),
      total: overdue.length + dueToday.length + active.length,
    };
  }

  <template>
    {{#let this.groups as |groups|}}
      {{#if this.unreturned.loading}}
        <p class="text-sm text-muted-foreground">Lädt...</p>
      {{else if (eq groups.total 0)}}
        <p class="text-sm text-muted-foreground">
          Keine aktiven Ausleihen vorhanden.
        </p>
      {{else}}
        <div class="space-y-4">
          {{#if (gt groups.overdue.length 0)}}
            <div>
              <div class="flex items-center gap-2 mb-2">
                <AlertCircle class="h-4 w-4 text-destructive" />
                <h3 class="text-sm font-semibold text-destructive">
                  Überfällig ({{groups.overdue.length}})
                </h3>
              </div>
              <div class="space-y-2">
                {{#each groups.overdue key="id" as |rental|}}
                  <RentalItem
                    @rental={{rental}}
                    @variant="overdue"
                    @onOpen={{@onOpenRental}}
                  />
                {{/each}}
              </div>
            </div>
          {{/if}}

          {{#if (gt groups.dueToday.length 0)}}
            <div>
              <div class="flex items-center gap-2 mb-2">
                <Clock class="h-4 w-4 text-yellow-800" />
                <h3 class="text-sm font-semibold text-yellow-800">
                  Heute fällig ({{groups.dueToday.length}})
                </h3>
              </div>
              <div class="space-y-2">
                {{#each groups.dueToday key="id" as |rental|}}
                  <RentalItem
                    @rental={{rental}}
                    @variant="duetoday"
                    @onOpen={{@onOpenRental}}
                  />
                {{/each}}
              </div>
            </div>
          {{/if}}

          {{#if (gt groups.active.length 0)}}
            <div>
              <h3 class="text-sm font-semibold mb-2">
                Weitere Ausleihen ({{groups.active.length}})
              </h3>
              <div class="space-y-2 max-h-[300px] overflow-y-auto">
                {{#each groups.activeShown key="id" as |rental|}}
                  <RentalItem
                    @rental={{rental}}
                    @variant="active"
                    @onOpen={{@onOpenRental}}
                  />
                {{/each}}
                {{#if (gt groups.active.length 10)}}
                  <Button
                    @variant="outline"
                    @size="sm"
                    @asChild={{true}}
                    @class="w-full"
                    as |btn|
                  >
                    <LinkTo @route="rentals" class={{btn.classes}}>
                      Alle
                      {{groups.active.length}}
                      Ausleihen anzeigen
                    </LinkTo>
                  </Button>
                {{/if}}
              </div>
            </div>
          {{/if}}
        </div>
      {{/if}}
    {{/let}}
  </template>
}
