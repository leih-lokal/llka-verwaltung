/**
 * In-memory versions of the PocketBase queries the dashboard widgets run
 */
import { endOfDay, parseISO, startOfDay } from 'date-fns';
import type DbService from '@/services/db';
import type { Item, RentalExpanded, ReservationExpanded } from '@/types';

/** Unreturned rentals, ordered by expected_on (hooks/use-unreturned-rentals.ts) */
export function unreturnedRentals(db: DbService): RentalExpanded[] {
  return db.rentals
    .filter((rental) => !rental.returned_on)
    .sort((a, b) => {
      const x = a.expected_on || '';
      const y = b.expected_on || '';
      return x < y ? -1 : x > y ? 1 : 0;
    });
}

/** Open reservations with pickup today, ordered by customer name */
export function todaysReservations(db: DbService): ReservationExpanded[] {
  const today = new Date();
  const startOfToday = startOfDay(today);
  const endOfToday = endOfDay(today);

  return (db.reservations as ReservationExpanded[])
    .filter((reservation) => {
      const pickupDate = parseISO(reservation.pickup);
      return (
        !reservation.done &&
        pickupDate >= startOfToday &&
        pickupDate <= endOfToday
      );
    })
    .sort((a, b) => a.customer_name.localeCompare(b.customer_name));
}

/** "0042 Name +2", or the item count if the first item is not expanded */
export function itemsSummary(
  firstItem: Pick<Item, 'iid' | 'name'> | undefined,
  itemCount: number,
): string {
  return firstItem
    ? `${String(firstItem.iid).padStart(4, '0')} ${firstItem.name}${itemCount > 1 ? ` +${itemCount - 1}` : ''}`
    : `${itemCount} ${itemCount === 1 ? 'Gegenstand' : 'Gegenstände'}`;
}
