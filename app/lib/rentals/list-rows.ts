import { htmlSafe } from '@ember/template';
import {
  getRentalStatusLabel,
  RENTAL_STATUS_COLORS,
} from '@/lib/constants/statuses';
import { calculateRentalStatus, formatDate } from '@/lib/utils/formatting';
import { getCopyCount } from '@/lib/utils/instance-data';
import { getReturnedCopyCount } from '@/lib/utils/partial-returns';
import { RentalStatus, type RentalExpanded } from '@/types';

/** A rental with the values the rentals list derives from it */
export function buildRentalRow(rental: RentalExpanded) {
  const status = calculateRentalStatus(rental);
  const customer = rental.expand?.customer;
  const customerIid = customer ? String(customer.iid).padStart(4, '0') : '';

  return {
    rental,
    customer,
    customerIid,
    style: htmlSafe(`background-color: ${RENTAL_STATUS_COLORS[status]}`),
    statusLabel: getRentalStatusLabel(status),
    isActive: status === RentalStatus.Active,
    openLabel: customer
      ? `Ausleihe von ${customerIid} ${customer.firstname} ${customer.lastname} vom ${formatDate(rental.rented_on)} öffnen`
      : `Ausleihe vom ${formatDate(rental.rented_on)} öffnen`,
    items: (rental.expand?.items ?? []).map((item) => {
      const copyCount = getCopyCount(rental.requested_copies, item.id);
      const returnedCount = getReturnedCopyCount(
        rental.returned_items,
        item.id,
      );
      return {
        item,
        copyCount,
        returnedCount,
        hasPartialReturn: returnedCount > 0 && returnedCount < copyCount,
        isReturned:
          (returnedCount > 0 && returnedCount === copyCount) ||
          Boolean(rental.returned_on),
      };
    }),
  };
}

export type RentalRow = ReturnType<typeof buildRentalRow>;
