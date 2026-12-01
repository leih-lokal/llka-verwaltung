/**
 * Unsaved, prefilled rental built from a reservation, for the rental sheet
 * (lib/utils/rental-template.ts, with the lookups done on the mock db)
 */
import type DbService from '@/services/db';
import type { RentalExpanded, ReservationExpanded } from '@/types';
import { dateToLocalString } from '@/lib/utils/formatting';

const DEFAULT_LOAN_DAYS = 7;

/**
 * The loan period starts on the pickup day if that day is still in the
 * future, otherwise today.
 */
export function getDefaultExpectedDate(
  pickup?: string | null,
  now: Date = new Date(),
): Date {
  let start = new Date(now.getFullYear(), now.getMonth(), now.getDate());

  if (pickup) {
    const pickupDate = new Date(pickup.replace(' ', 'T'));
    if (!isNaN(pickupDate.getTime())) {
      const pickupDay = new Date(
        pickupDate.getFullYear(),
        pickupDate.getMonth(),
        pickupDate.getDate(),
      );
      if (pickupDay > start) {
        start = pickupDay;
      }
    }
  }

  return new Date(
    start.getFullYear(),
    start.getMonth(),
    start.getDate() + DEFAULT_LOAN_DAYS,
  );
}

export function rentalTemplateFromReservation(
  db: DbService,
  reservation: ReservationExpanded,
): RentalExpanded {
  const now = new Date();
  const customer = reservation.customer_iid
    ? db.customers.find((c) => c.iid === reservation.customer_iid)
    : undefined;
  const items = (reservation.expand?.items ?? []).flatMap(
    (reserved) => db.items.find((item) => item.iid === reserved.iid) ?? [],
  );

  return {
    id: '',
    customer: customer?.id ?? '',
    items: items.map((item) => item.id),
    deposit: items.reduce((sum, item) => sum + (item.deposit || 0), 0),
    deposit_back: 0,
    rented_on: dateToLocalString(now),
    returned_on: '',
    expected_on: dateToLocalString(
      getDefaultExpectedDate(reservation.pickup, now),
    ),
    extended_on: '',
    remark: reservation.comments || '',
    employee: '',
    employee_back: '',
    created: '',
    updated: '',
    collectionId: '',
    collectionName: 'rental',
    expand: {
      customer,
      items,
    },
  } as RentalExpanded;
}
