import type DbService from '@/services/db';
import type { Customer, Item, RentalExpanded } from '@/types';
import { dateToLocalString } from '@/lib/utils/formatting';
import { getCopyCount, type InstanceData } from '@/lib/utils/instance-data';

export const DEFAULT_LOAN_DAYS = 7;

/**
 * Default expected return date for a new rental (local midnight): the loan
 * period starts on the pickup day if that day is in the future, otherwise
 * today. Port of lib/utils/rental-template.ts.
 */
export function getDefaultExpectedDate(
  pickup?: string | null,
  now: Date = new Date(),
): Date {
  let start = new Date(now.getFullYear(), now.getMonth(), now.getDate());

  if (pickup) {
    // PocketBase separates date and time with a space
    const pickupDate = new Date(pickup.replace(' ', 'T'));
    if (!isNaN(pickupDate.getTime())) {
      const pickupDay = new Date(
        pickupDate.getFullYear(),
        pickupDate.getMonth(),
        pickupDate.getDate(),
      );
      if (pickupDay > start) start = pickupDay;
    }
  }

  return new Date(
    start.getFullYear(),
    start.getMonth(),
    start.getDate() + DEFAULT_LOAN_DAYS,
  );
}

export function calculateRentalDeposit(
  items: Pick<Item, 'id' | 'deposit'>[],
  requestedCopies?: InstanceData,
): number {
  return items.reduce(
    (sum, item) =>
      sum + (item.deposit || 0) * getCopyCount(requestedCopies, item.id),
    0,
  );
}

export interface RentalTemplateData {
  customer?: Customer;
  items: Item[];
  /** Reservation pickup datetime, used for the default expected return date */
  pickup?: string;
  /** Explicit expected return date; takes precedence over the pickup rule */
  expectedOn?: string;
  remark?: string;
}

/** Unsaved rental (empty id) the rental sheet opens with. */
export function buildRentalTemplate({
  customer,
  items,
  pickup,
  expectedOn,
  remark,
}: RentalTemplateData): RentalExpanded {
  const now = new Date();

  return {
    id: '',
    customer: customer?.id ?? '',
    items: items.map((item) => item.id),
    deposit: calculateRentalDeposit(items),
    deposit_back: 0,
    rented_on: dateToLocalString(now),
    returned_on: '',
    expected_on:
      expectedOn || dateToLocalString(getDefaultExpectedDate(pickup, now)),
    extended_on: '',
    remark: remark || '',
    employee: '',
    employee_back: '',
    created: '',
    updated: '',
    collectionId: '',
    collectionName: 'rental',
    expand: { customer, items },
  } as RentalExpanded;
}

export interface RentalTemplateOptions {
  customerIid?: number;
  itemIids?: number[];
  pickup?: string;
  comments?: string;
}

/** Rental template from customer and item iids; unknown iids are left out. */
export function createRentalTemplate(
  db: DbService,
  { customerIid, itemIids = [], pickup, comments }: RentalTemplateOptions,
): RentalExpanded {
  const customer = customerIid
    ? db.customers.find((each) => each.iid === customerIid)
    : undefined;
  const found = itemIids.map((iid) =>
    db.items.find((each) => each.iid === iid),
  );
  // as in React: one missing item drops all of them
  const items = found.every((item) => item) ? (found as Item[]) : [];

  return buildRentalTemplate({ customer, items, pickup, remark: comments });
}
