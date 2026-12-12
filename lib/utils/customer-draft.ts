/**
 * Prefill for the customer sheet from the contact details a reservation
 * stores for a customer who isn't registered yet
 */

import type { Customer, Reservation } from '@/types';
import { formatPhoneNumber } from './formatting';

export interface ReservationContact {
  customer_name?: string;
  customer_email?: string;
  customer_phone?: string;
}

/**
 * Unsaved customer (no id) for the customer sheet. The full name is split at
 * the first space: first word = first name, rest = last name. Staff can fix
 * the split in the sheet before saving.
 */
export function customerDraftFromContact(contact: ReservationContact): Partial<Customer> {
  const [firstname = '', ...rest] = (contact.customer_name || '').trim().split(/\s+/);

  return {
    firstname,
    lastname: rest.join(' '),
    email: contact.customer_email || undefined,
    phone: formatPhoneNumber(contact.customer_phone || '') || undefined,
  };
}

/** Whether a reservation is still waiting for a registered customer */
export function reservationNeedsCustomer(
  reservation: Pick<Reservation, 'customer_iid' | 'is_new_customer'>
): boolean {
  return reservation.is_new_customer || !reservation.customer_iid;
}
