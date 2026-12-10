/**
 * List columns whose table header is a text label, per list, and where
 * their translations live (`<prefix>.<column id with dashes>`). Free of
 * imports so scripts/check-translations.mjs can load it and check every
 * key; use headerLabel() from column-configs.ts to render one.
 */
export const TEXT_HEADER_COLUMNS = {
	customers: {
		prefix: 'customers.column',
		ids: [
			'iid',
			'name',
			'email',
			'phone',
			'street',
			'postal_code',
			'city',
			'registered_on',
			'renewed_on',
			'remark',
		],
	},
	items: {
		prefix: 'items.column',
		ids: [
			'iid',
			'name',
			'brand',
			'model',
			'category',
			'status',
			'msrp',
			'description',
			'packaging',
			'manual',
			'internal_note',
			'added_on',
		],
	},
	rentals: {
		prefix: 'rentals.header',
		ids: [
			'customer',
			'items',
			'rented_on',
			'expected_on',
			'returned_on',
			'extended_on',
			'remark',
		],
	},
	reservations: {
		prefix: 'reservations.header',
		ids: [
			'customer_name',
			'items',
			'customer_phone',
			'pickup',
			'customer_email',
			'customer_iid',
			'comments',
			'on_premises',
		],
	},
} as const;

export type HeaderList = keyof typeof TEXT_HEADER_COLUMNS;

/** Translation key of a column's text header; undefined for icon headers */
export function headerLabelKey(
	list: HeaderList,
	columnId: string,
): string | undefined {
	const { prefix, ids } = TEXT_HEADER_COLUMNS[list];
	return (ids as readonly string[]).includes(columnId)
		? `${prefix}.${columnId.replace(/_/g, '-')}`
		: undefined;
}
