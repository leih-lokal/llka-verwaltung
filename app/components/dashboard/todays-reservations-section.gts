/**
 * Today's reservations section with complete-to-rental functionality
 */
import Component from '@glimmer/component';
import { service } from '@ember/service';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { eq } from 'ember-truth-helpers';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { itemsSummary, todaysReservations } from '@/lib/dashboard/queries';
import type DbService from '@/services/db';
import type ToastService from '@/services/toast';
import type { ReservationExpanded } from '@/types';
import ArrowsUpFromLine from '~icons/lucide/arrows-up-from-line';
import CheckCircle2 from '~icons/lucide/circle-check';
import ExternalLink from '~icons/lucide/external-link';

const itemsText = (reservation: ReservationExpanded) =>
  itemsSummary(reservation.expand?.items?.[0], reservation.items?.length || 0);

export interface TodaysReservationsSectionSignature {
  Args: {
    /** Opens the rental sheet prefilled from the reservation */
    onCompleteReservation: (reservation: ReservationExpanded) => void;
    /** Opens the reservation in the reservation sheet */
    onOpenReservation: (reservation: ReservationExpanded) => void;
    onReservationCompleted?: () => void;
  };
}

export class TodaysReservationsSection extends Component<TodaysReservationsSectionSignature> {
  @service declare db: DbService;
  @service declare toast: ToastService;

  get reservations() {
    return todaysReservations(this.db);
  }

  handleMarkAsDone = (reservationId: string) => {
    if (!confirm('Reservierung als erledigt markieren?')) return;

    this.db.update('reservations', reservationId, { done: true });
    this.toast.success('Reservierung als erledigt markiert');
    this.args.onReservationCompleted?.();
  };

  <template>
    {{#if (eq this.reservations.length 0)}}
      <p class="text-sm text-muted-foreground">
        Keine Reservierungen für heute geplant.
      </p>
    {{else}}
      <div class="space-y-2">
        {{#each this.reservations key="id" as |reservation|}}
          <div
            class="flex items-center gap-3 p-2.5 rounded border bg-muted/30 hover:bg-muted/50 transition-colors text-sm"
          >
            <div class="flex items-center gap-1.5 min-w-[160px]">
              <span class="font-medium truncate">
                {{reservation.customer_name}}
              </span>
              {{#if reservation.is_new_customer}}
                <Badge @class="text-[10px] px-1.5 py-0.5">Neu</Badge>
              {{/if}}
            </div>

            {{#if reservation.otp}}
              <div class="bg-red-100 border border-red-300 rounded px-2.5 py-1">
                <span class="font-mono font-bold text-red-600 tracking-wide">
                  {{reservation.otp}}
                </span>
              </div>
            {{/if}}

            <div class="flex-1 min-w-0 truncate text-muted-foreground">
              {{itemsText reservation}}
            </div>

            <div class="flex items-center gap-1">
              <Button
                @size="sm"
                @variant="default"
                @class="h-8 w-8 p-0"
                title="In Ausleihe umwandeln"
                {{on "click" (fn @onCompleteReservation reservation)}}
              >
                <ArrowsUpFromLine class="h-4 w-4" />
              </Button>
              <Button
                @size="sm"
                @variant="ghost"
                @class="h-8 w-8 p-0"
                title="Als erledigt markieren"
                {{on "click" (fn this.handleMarkAsDone reservation.id)}}
              >
                <CheckCircle2 class="h-4 w-4" />
              </Button>
              <Button
                @size="sm"
                @variant="ghost"
                @class="h-8 w-8 p-0"
                title="Details anzeigen"
                {{on "click" (fn @onOpenReservation reservation)}}
              >
                <ExternalLink class="h-4 w-4" />
              </Button>
            </div>

            {{#if reservation.comments}}
              <div class="text-muted-foreground" title={{reservation.comments}}>
                💬
              </div>
            {{/if}}
          </div>
        {{/each}}
      </div>
    {{/if}}
  </template>
}
