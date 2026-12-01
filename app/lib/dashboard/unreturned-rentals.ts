/**
 * Live list of unreturned rentals (with customer and items expanded) for the
 * dashboard widgets; port of hooks/use-unreturned-rentals.ts. Loads once,
 * then follows realtime rental events; loads again after a realtime pause or
 * reconnect.
 */
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { getOwner } from '@ember/owner';
import { collections } from '@/lib/pocketbase/client';
import { subscribeRealtime } from '@/lib/pocketbase/realtime-subscription';
import {
  removeRental,
  upsertUnreturnedRental,
} from '@/lib/utils/unreturned-rentals';
import type { Rental, RentalExpanded } from '@/types';

export class UnreturnedRentals {
  /** Unreturned rentals, ordered by expected_on */
  @tracked rentals: RentalExpanded[] = [];
  /** True until the initial load has finished */
  @tracked loading = true;

  // Latest event number per rental id. A getOne that resolves after a newer
  // event for the same rental is discarded.
  private eventSeq = new Map<string, number>();
  // Id of the latest load; a superseded load's response is dropped
  private loadId = 0;

  /** `owner` is the component the list belongs to */
  constructor(private owner: object) {
    void this.load();

    // Same rules for every event: upsert while unreturned, drop once returned
    subscribeRealtime<Rental>(owner, 'rental', {
      onCreated: (rental) => {
        if (!rental.returned_on) void this.fetchAndUpsert(rental.id);
      },
      onUpdated: (rental) => {
        if (rental.returned_on) this.drop(rental.id);
        else void this.fetchAndUpsert(rental.id);
      },
      onDeleted: (rental) => this.drop(rental.id),
      onResubscribe: () => this.load(),
    });
  }

  private get gone() {
    return isDestroying(this.owner) || isDestroyed(this.owner);
  }

  private nextSeq(id: string) {
    const seq = (this.eventSeq.get(id) ?? 0) + 1;
    this.eventSeq.set(id, seq);
    return seq;
  }

  // Rentals that got a realtime event while the request ran keep what the
  // event handlers made of them, as the response may predate that event.
  load = async () => {
    const loadId = ++this.loadId;
    const seqAtStart = new Map(this.eventSeq);
    try {
      const result = await collections.rentals().getFullList<RentalExpanded>({
        expand: 'customer,items',
        filter: 'returned_on = ""',
        sort: 'expected_on',
      });
      if (this.gone || loadId !== this.loadId) return;
      const changed = new Set<string>();
      this.eventSeq.forEach((seq, id) => {
        if (seqAtStart.get(id) !== seq) changed.add(id);
      });
      this.rentals = this.rentals
        .filter((r) => changed.has(r.id))
        .reduce(
          upsertUnreturnedRental,
          result.filter((r) => !changed.has(r.id)),
        );
    } catch (error) {
      if (this.gone || loadId !== this.loadId) return;
      console.error('Failed to load rentals:', error);
      getOwner(this.owner)
        ?.lookup('service:toast')
        .error('Fehler beim Laden der Ausleihen');
    } finally {
      if (!this.gone && loadId === this.loadId) this.loading = false;
    }
  };

  private async fetchAndUpsert(id: string) {
    const seq = this.nextSeq(id);
    try {
      const expanded = await collections
        .rentals()
        .getOne<RentalExpanded>(id, { expand: 'customer,items' });
      if (this.gone || this.eventSeq.get(id) !== seq) return;
      this.rentals = upsertUnreturnedRental(this.rentals, expanded);
    } catch (err) {
      console.error('Error fetching expanded rental:', err);
    }
  }

  private drop(id: string) {
    this.nextSeq(id);
    this.rentals = removeRental(this.rentals, id);
  }
}
