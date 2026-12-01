import { isDestroyed, isDestroying } from '@ember/destroyable';
import { cached, tracked } from '@glimmer/tracking';

import { collections, pb } from '@/lib/pocketbase/client';
import {
  buildBookingGrid,
  generateMonthDates,
  OVERFLOW_DAYS,
} from '@/lib/utils/booking-grid';

import type { BookingExpanded, Item } from '@/types';

const pad = (n: number) => String(n).padStart(2, '0');

/**
 * Booking grid data (hooks/use-booking-grid.ts in the React app): fetches
 * protected items and the bookings of the shown month, places them in lanes,
 * and exposes month navigation. `owner` is the component that uses it.
 */
export class BookingGridState {
  @tracked year = new Date().getFullYear();
  /** 0-indexed */
  @tracked month = new Date().getMonth();
  @tracked items: Item[] = [];
  @tracked bookings: BookingExpanded[] = [];
  @tracked isLoading = true;
  /** The booking collection is missing on the server */
  @tracked unsupported = false;

  // Fast month navigation can let an older response arrive last; only the
  // latest request may update state.
  private latestRequest = 0;

  constructor(private owner: object) {}

  @cached
  get dates() {
    return generateMonthDates(this.year, this.month, OVERFLOW_DAYS);
  }

  @cached
  get grid() {
    return buildBookingGrid(this.items, this.bookings);
  }

  get columns() {
    return this.grid.columns;
  }

  get bookingSlots() {
    return this.grid.bookingSlots;
  }

  refetch = async () => {
    const requestId = ++this.latestRequest;
    const isStale = () =>
      requestId !== this.latestRequest ||
      isDestroying(this.owner) ||
      isDestroyed(this.owner);
    const { year, month } = this;

    this.isLoading = true;
    try {
      const rangeStart = new Date(year, month, 1 - OVERFLOW_DAYS);
      const rangeEnd = new Date(year, month + 1, OVERFLOW_DAYS);

      const firstDayStr = `${rangeStart.getFullYear()}-${pad(rangeStart.getMonth() + 1)}-${pad(rangeStart.getDate())} 00:00:00.000Z`;
      const lastDayStr = `${rangeEnd.getFullYear()}-${pad(rangeEnd.getMonth() + 1)}-${pad(rangeEnd.getDate())} 23:59:59.999Z`;

      const [itemsResult, bookingsResult] = await Promise.all([
        collections.items().getFullList<Item>({
          filter: "is_protected=true && status!='deleted'",
          sort: 'iid',
        }),
        collections.bookings().getFullList<BookingExpanded>({
          filter: pb.filter('start_date <= {:last} && end_date >= {:first}', {
            last: lastDayStr,
            first: firstDayStr,
          }),
          sort: 'start_date',
          expand: 'item,customer',
        }),
      ]);

      if (isStale()) return;
      this.items = itemsResult;
      this.bookings = bookingsResult;
    } catch (err) {
      if (isStale()) return;
      if (
        err &&
        typeof err === 'object' &&
        'status' in err &&
        (err as { status: number }).status === 404
      ) {
        this.unsupported = true;
      } else {
        console.error('Error fetching booking grid data:', err);
      }
    } finally {
      if (!isStale()) this.isLoading = false;
    }
  };

  prevMonth = () => {
    if (this.month === 0) {
      this.year -= 1;
      this.month = 11;
    } else {
      this.month -= 1;
    }
    void this.refetch();
  };

  nextMonth = () => {
    if (this.month === 11) {
      this.year += 1;
      this.month = 0;
    } else {
      this.month += 1;
    }
    void this.refetch();
  };

  goToToday = () => {
    const now = new Date();
    this.year = now.getFullYear();
    this.month = now.getMonth();
    void this.refetch();
  };
}
