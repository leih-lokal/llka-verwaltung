import { addDays } from 'date-fns';

import { dateToLocalString } from '@/lib/utils/formatting';

import type DbService from '@/services/db';
import type { BookingExpanded, Customer, RentalExpanded } from '@/types';

/**
 * Unsaved rental (empty id) prefilled from a reserved booking: the logic of
 * buildRentalTemplate in the React app's lib/utils/rental-template.ts.
 */
export function buildRentalFromBooking(
  db: DbService,
  booking: BookingExpanded,
): RentalExpanded {
  const customer =
    (booking.customer
      ? db.find<Customer>('customers', booking.customer)
      : undefined) ?? booking.expand?.customer;
  const items = booking.expand?.item ? [booking.expand.item] : [];
  const now = new Date();

  return {
    id: '',
    customer: customer?.id ?? '',
    items: items.map((item) => item.id),
    deposit: items.reduce((sum, item) => sum + (item.deposit || 0), 0),
    deposit_back: 0,
    rented_on: dateToLocalString(now),
    returned_on: '',
    expected_on: booking.end_date || dateToLocalString(addDays(now, 7)),
    extended_on: '',
    remark: booking.notes || '',
    employee: '',
    employee_back: '',
    created: '',
    updated: '',
    collectionId: '',
    collectionName: 'rental',
    expand: { customer, items },
  } as RentalExpanded;
}
