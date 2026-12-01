import type DbService from '@/services/db';
import { getCopyCount } from '@/lib/utils/instance-data';
import { getReturnedCopyCount } from '@/lib/utils/partial-returns';

export interface ItemAvailability {
  totalCopies: number;
  rentedCopies: number;
  availableCopies: number;
}

/**
 * Copies of each item still out in unreturned rentals (partial returns
 * included) against the item's copies. Port of lib/utils/item-availability.ts.
 */
export function getMultipleItemAvailability(
  db: DbService,
  itemIds: string[],
  excludeRentalId?: string,
): Map<string, ItemAvailability> {
  const availabilityMap = new Map<string, ItemAvailability>();

  for (const itemId of itemIds) {
    const item = db.items.find((each) => each.id === itemId);
    // an item missing from the db has no rentable copies
    const totalCopies = item ? item.copies || 1 : 0;
    let rentedCopies = 0;

    for (const rental of db.rentals) {
      if (excludeRentalId && rental.id === excludeRentalId) continue;
      if (rental.returned_on || !rental.items.includes(itemId)) continue;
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
