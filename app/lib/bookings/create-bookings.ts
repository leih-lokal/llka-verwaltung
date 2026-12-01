import {
  bookingCapacityError,
  getBookingCapacity,
} from '@/lib/utils/booking-capacity';

import type DbService from '@/services/db';
import type { Booking } from '@/types';

/** Fields sent when creating a booking record */
export type NewBooking = Omit<
  Booking,
  'id' | 'created' | 'updated' | 'associated_rental'
>;

/** The requested copies aren't free. The message is user-facing. */
export class BookingConflictError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'BookingConflictError';
  }
}

/**
 * Throw a BookingConflictError unless `requested` more copies of the item
 * are free on every day of [start, end].
 */
export function assertBookingCapacity(
  db: DbService,
  itemId: string,
  copies: number | undefined,
  start: string,
  end: string,
  requested: number,
): void {
  const capacity = getBookingCapacity(
    copies,
    db.bookings.filter((b) => b.item === itemId),
    start,
    end,
  );
  const message = bookingCapacityError(capacity, requested);
  if (message) throw new BookingConflictError(message);
}

/** Create `count` identical bookings (one per copy) after checking capacity. */
export function createBookings(
  db: DbService,
  data: NewBooking,
  count: number,
  copies: number | undefined,
): Booking[] {
  assertBookingCapacity(
    db,
    data.item,
    copies,
    data.start_date,
    data.end_date,
    count,
  );
  return Array.from({ length: count }, () =>
    db.create<Booking>('bookings', data),
  );
}
