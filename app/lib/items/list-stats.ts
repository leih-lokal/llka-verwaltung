/**
 * Rental statistics of the items list, computed from the mock db
 */

import { differenceInDays, parseISO } from 'date-fns';
import type { Item, ItemWithStats, Rental } from '@/types';

export function enrichItemsWithStats(
  items: readonly Item[],
  rentals: readonly Rental[],
): ItemWithStats[] {
  const statsMap = new Map<
    string,
    { total: number; active: number; lastRented: string | null }
  >();

  for (const rental of rentals) {
    for (const itemId of rental.items) {
      const stats = statsMap.get(itemId) ?? {
        total: 0,
        active: 0,
        lastRented: null,
      };
      stats.total++;
      if (!rental.returned_on) stats.active++;
      if (!stats.lastRented || rental.rented_on > stats.lastRented) {
        stats.lastRented = rental.rented_on;
      }
      statsMap.set(itemId, stats);
    }
  }

  const today = new Date();
  return items.map((item) => {
    const stats = statsMap.get(item.id);
    return {
      ...item,
      total_rentals: stats?.total ?? 0,
      active_rentals: stats?.active ?? 0,
      days_since_last_rental: stats?.lastRented
        ? differenceInDays(today, parseISO(stats.lastRented))
        : null,
    };
  });
}
