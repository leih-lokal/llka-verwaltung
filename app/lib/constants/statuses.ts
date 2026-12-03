/**
 * Status constants and utilities
 */

import { BookingStatus, ItemStatus, RentalStatus } from '@/types';
import { translatedOptions, translatedRecord } from '@/lib/i18n';

/**
 * Item status labels (translations under `status.item`)
 */
export const ITEM_STATUS_LABELS = translatedRecord(
  'status.item',
  Object.values(ItemStatus),
);

/**
 * Item status colors (for badges)
 * - InStock (available): red/destructive to stand out
 * - All others: grey/secondary
 */
export const ITEM_STATUS_COLORS: Record<
  ItemStatus,
  'default' | 'secondary' | 'destructive' | 'outline'
> = {
  [ItemStatus.InStock]: 'destructive',
  [ItemStatus.OutOfStock]: 'secondary',
  [ItemStatus.Reserved]: 'secondary',
  [ItemStatus.OnBackorder]: 'secondary',
  [ItemStatus.Lost]: 'secondary',
  [ItemStatus.Repairing]: 'secondary',
  [ItemStatus.ForSale]: 'secondary',
  [ItemStatus.Deleted]: 'secondary',
};

/**
 * Item status options for selects/filters
 */
export const ITEM_STATUS_OPTIONS = translatedOptions(
  Object.values(ItemStatus),
  (status) => `status.item.${status}`,
);

/**
 * Rental status labels (translations under `status.rental`)
 */
export const RENTAL_STATUS_LABELS = translatedRecord(
  'status.rental',
  Object.values(RentalStatus),
);

/**
 * Rental status colors (for row highlighting)
 */
export const RENTAL_STATUS_COLORS: Record<RentalStatus, string> = {
  [RentalStatus.Active]: 'transparent',
  [RentalStatus.Returned]: 'hsl(120 60% 92%)', // faint green tint for all returned
  [RentalStatus.PartiallyReturned]: 'hsl(45 80% 88%)', // yellow tint for partial returns
  [RentalStatus.Overdue]: 'hsl(0 80% 92%)', // more visible light red
  [RentalStatus.DueToday]: 'hsl(210 70% 92%)', // more visible light blue
  [RentalStatus.ReturnedToday]: 'hsl(120 60% 92%)', // more visible light green
};

/**
 * Booking status labels (translations under `status.booking`)
 */
export const BOOKING_STATUS_LABELS = translatedRecord(
  'status.booking',
  Object.values(BookingStatus),
);

/**
 * Booking status colors (for grid blocks)
 */
export const BOOKING_STATUS_COLORS: Record<BookingStatus, string> = {
  [BookingStatus.Reserved]: 'hsl(210 70% 92%)',
  [BookingStatus.Active]: 'hsl(120 60% 92%)',
  [BookingStatus.Returned]: 'hsl(0 0% 92%)',
  [BookingStatus.Overdue]: 'hsl(0 80% 92%)',
};

/**
 * Booking status text colors (for grid block text)
 */
export const BOOKING_STATUS_TEXT_COLORS: Record<BookingStatus, string> = {
  [BookingStatus.Reserved]: 'hsl(210 70% 30%)',
  [BookingStatus.Active]: 'hsl(120 60% 25%)',
  [BookingStatus.Returned]: 'hsl(0 0% 40%)',
  [BookingStatus.Overdue]: 'hsl(0 80% 30%)',
};

/**
 * Get item status label
 */
export function getItemStatusLabel(status: ItemStatus): string {
  return ITEM_STATUS_LABELS[status] || status;
}

/**
 * Get rental status label
 */
export function getRentalStatusLabel(status: RentalStatus): string {
  return RENTAL_STATUS_LABELS[status] || status;
}
