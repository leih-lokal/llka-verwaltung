import { format, parse } from 'date-fns';
import { buildCustomerSearchFilter } from '@/lib/filters/filter-utils';
import { translate } from '@/lib/i18n';
import { collections, pb } from '@/lib/pocketbase/client';
import { isValidPhoneNumber } from '@/lib/utils/formatting';
import type { Customer, Item } from '@/types';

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
		errors.customer_phone = translate(
			'reservations.validation.phone-invalid',
		);
	}
	if (
		values.customer_email !== '' &&
		!EMAIL.test(values.customer_email)
	) {
		errors.customer_email = translate(
			'reservations.validation.email-invalid',
		);
	}
	if (values.item_ids.length < 1) {
		errors.item_ids = translate(
			'reservations.validation.items-required',
		);
	}
	return errors;
}

/** Customers by iid (numeric term) or name, as the React sheet's picker asks for them. */
export async function searchCustomers(term: string): Promise<Customer[]> {
	const result = await collections.customers().getList<Customer>(1, 20, {
		filter: buildCustomerSearchFilter(term),
		sort: /^\d+$/.test(term) ? 'iid' : 'lastname,firstname',
	});
	return result.items;
}

/** Items that can be reserved: in stock, not protected, matching iid, name, brand or model. */
export async function searchItems(term: string): Promise<Item[]> {
	const filters = [];
	if (/^\d+$/.test(term)) {
		filters.push(`iid=${parseInt(term, 10)}`);
	}
	filters.push(
		pb.filter('name ~ {:q} || brand ~ {:q} || model ~ {:q}', {
			q: term,
		}),
	);

	const result = await collections.items().getList<Item>(1, 20, {
		filter: `(${filters.join(' || ')}) && status='instock' && is_protected=false`,
		sort: 'name',
	});
	return result.items;
}
