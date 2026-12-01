/**
 * Item copy availability across unreturned rentals, computed from the mock db
 * (same counting as lib/utils/item-availability.ts in the React app).
 */

import { getCopyCount } from '@/lib/utils/instance-data';
import { getReturnedCopyCount } from '@/lib/utils/partial-returns';

import type DbService from '@/services/db';

export interface ItemAvailability {
  /** Total number of copies this item has */
  totalCopies: number;
  /** Number of copies currently rented out */
  rentedCopies: number;
  /** Number of copies available for rent */
  availableCopies: number;
}

/**
 * Availability for several items. An item missing from the db has no
 * rentable copies.
 *
 * @param excludeRentalId - Rental to leave out of the count (the one being edited)
 */
export function getMultipleItemAvailability(
  db: DbService,
  itemIds: string[],
  excludeRentalId?: string,
): Map<string, ItemAvailability> {
  const availabilityMap = new Map<string, ItemAvailability>();

  for (const itemId of itemIds) {
    const item = db.items.find((each) => each.id === itemId);
    const totalCopies = item ? item.copies || 1 : 0;

    let rentedCopies = 0;
    for (const rental of db.rentals) {
      if (rental.id === excludeRentalId || rental.returned_on) continue;
      if (!rental.items.includes(itemId)) continue;
      rentedCopies +=
        getCopyCount(rental.requested_copies, itemId) -
        getReturnedCopyCount(rental.returned_items, itemId);
    }

    availabilityMap.set(itemId, {
      totalCopies,
      rentedCopies,
      availableCopies: Math.max(0, totalCopies - rentedCopies),
    });
  }

  return availabilityMap;
}
