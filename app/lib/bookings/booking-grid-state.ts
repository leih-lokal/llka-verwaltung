import { cached, tracked } from '@glimmer/tracking';

import {
  buildBookingGrid,
  generateMonthDates,
  OVERFLOW_DAYS,
} from '@/lib/utils/booking-grid';

import { ItemStatus } from '@/types';

import type DbService from '@/services/db';
import type { BookingExpanded, Customer, Item } from '@/types';

const pad = (n: number) => String(n).padStart(2, '0');

/**
 * Booking grid data (hooks/use-booking-grid.ts in the React app): protected
 * items and the bookings of the shown month, placed in lanes, plus month
 * navigation. Everything derives from the mock db, so there is no refetch.
 */
export class BookingGridState {
  @tracked year = new Date().getFullYear();
  /** 0-indexed */
  @tracked month = new Date().getMonth();
  isLoading = false;
  unsupported = false;

  constructor(private db: DbService) {}

  @cached
  get dates() {
    return generateMonthDates(this.year, this.month, OVERFLOW_DAYS);
  }

  @cached
  get items(): Item[] {
    return this.db.items
      .filter((item) => item.is_protected && item.status !== ItemStatus.Deleted)
      .sort((a, b) => a.iid - b.iid);
  }

  @cached
  get bookings(): BookingExpanded[] {
    const rangeStart = new Date(this.year, this.month, 1 - OVERFLOW_DAYS);
    const rangeEnd = new Date(this.year, this.month + 1, OVERFLOW_DAYS);
    const day = (d: Date) =>
      `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
    const first = `${day(rangeStart)} 00:00:00.000Z`;
    const last = `${day(rangeEnd)} 23:59:59.999Z`;

    return this.db.bookings
      .filter((b) => b.start_date <= last && b.end_date >= first)
      .sort((a, b) => a.start_date.localeCompare(b.start_date))
      .map((b) => ({
        ...b,
        expand: {
          item: this.db.find<Item>('items', b.item)!,
          customer: b.customer
            ? this.db.find<Customer>('customers', b.customer)
            : undefined,
        },
      }));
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

  prevMonth = () => {
    if (this.month === 0) {
      this.year -= 1;
      this.month = 11;
    } else {
      this.month -= 1;
    }
  };

  nextMonth = () => {
    if (this.month === 11) {
      this.year += 1;
      this.month = 0;
    } else {
      this.month += 1;
    }
  };

  goToToday = () => {
    const now = new Date();
    this.year = now.getFullYear();
    this.month = now.getMonth();
  };
}
