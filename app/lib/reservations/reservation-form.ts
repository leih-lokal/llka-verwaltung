import { format, parse } from 'date-fns';
import { isValidPhoneNumber } from '@/lib/utils/formatting';
import { ItemStatus, type Customer, type Item } from '@/types';

const LOCAL_INPUT_FORMAT = "yyyy-MM-dd'T'HH:mm";

export const toLocalInput = (d: Date) => format(d, LOCAL_INPUT_FORMAT);
export const fromLocalInput = (s: string) =>
  parse(s, LOCAL_INPUT_FORMAT, new Date());

export interface ReservationFormValues {
  customer_iid: number | undefined;
  customer_name: string;
  customer_phone: string;
  customer_email: string;
  is_new_customer: boolean;
  item_ids: string[];
  pickup: string;
  comments: string;
  done: boolean;
  on_premises: boolean;
}

export type ReservationFormErrors = Partial<
  Record<'customer_phone' | 'customer_email' | 'item_ids', string>
>;

// zod 3 email pattern, so the same addresses pass as in the React form
const EMAIL =
  /^(?!\.)(?!.*\.\.)([A-Z0-9_'+\-.]*)[A-Z0-9_+-]@([A-Z0-9][A-Z0-9-]*\.)+[A-Z]{2,}$/i;

export function validateReservation(
  values: ReservationFormValues,
): ReservationFormErrors {
  const errors: ReservationFormErrors = {};
  if (!isValidPhoneNumber(values.customer_phone)) {
    errors.customer_phone = 'Ungültige Telefonnummer';
  }
  if (values.customer_email !== '' && !EMAIL.test(values.customer_email)) {
    errors.customer_email = 'Ungültige E-Mail-Adresse';
  }
  if (values.item_ids.length < 1) {
    errors.item_ids = 'Mindestens ein Artikel ist erforderlich';
  }
  return errors;
}

const contains = (value: string | undefined, term: string) =>
  (value ?? '').toLowerCase().includes(term.toLowerCase());

const byText = (a: string, b: string) => a.localeCompare(b, 'de');

/** In-memory version of buildCustomerSearchFilter plus the sheet's sort and limit. */
export function searchCustomers(customers: Customer[], term: string) {
  if (!term || term.length < 2) return [];

  if (/^\d+$/.test(term)) {
    const iid = parseInt(term, 10);
    return customers.filter((customer) => customer.iid === iid).slice(0, 20);
  }

  const trimmed = term.trim();
  const parts = trimmed.split(/\s+/);
  const first = parts[0] ?? '';
  const last = parts.slice(1).join(' ');

  return customers
    .filter(
      (customer) =>
        (trimmed.includes(' ') &&
          ((contains(customer.firstname, first) &&
            contains(customer.lastname, last)) ||
            (contains(customer.firstname, last) &&
              contains(customer.lastname, first)))) ||
        contains(customer.firstname, trimmed) ||
        contains(customer.lastname, trimmed),
    )
    .sort(
      (a, b) =>
        byText(a.lastname, b.lastname) || byText(a.firstname, b.firstname),
    )
    .slice(0, 20);
}

/** Items that can be reserved: in stock, not protected, matching iid, name, brand or model. */
export function searchItems(items: Item[], term: string) {
  if (!term || term.length < 2) return [];

  const iid = /^\d+$/.test(term) ? parseInt(term, 10) : null;

  return items
    .filter(
      (item) =>
        item.status === ItemStatus.InStock &&
        !item.is_protected &&
        (item.iid === iid ||
          contains(item.name, term) ||
          contains(item.brand, term) ||
          contains(item.model, term)),
    )
    .sort((a, b) => byText(a.name, b.name))
    .slice(0, 20);
}
