/**
 * Column configurations for table views
 */

import { translate } from '@/lib/i18n';
import { headerLabelKey, type HeaderList } from './header-columns';

export interface ColumnConfig {
	id: string;
	label: string;
	defaultVisible: boolean;
	sortable: boolean;
	/** PocketBase field name for sorting (if different from id) */
	sortField?: string;
}

export interface EntityColumnConfig {
	columns: ColumnConfig[];
	defaultSort: string;
}

// ============================================================================
// CUSTOMERS
// ============================================================================

// Labels are getters: translated when shown, not when the module loads
export const customersColumnConfig: EntityColumnConfig = {
	columns: [
		{
			id: 'iid',
			get label() {
				return translate('customers.column.iid');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'name',
			get label() {
				return translate('customers.column.name');
			},
			defaultVisible: true,
			sortable: true,
			sortField: 'firstname', // Sort by firstname
		},
		{
			id: 'email',
			get label() {
				return translate('customers.column.email');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'newsletter',
			get label() {
				return translate('customers.column.newsletter');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'registered_on',
			get label() {
				return translate(
					'customers.column.registered-on',
				);
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'active_rentals',
			get label() {
				return translate(
					'customers.column.active-rentals',
				);
			},
			defaultVisible: true,
			sortable: false, // Computed from customer_rentals view
		},
		{
			id: 'total_rentals',
			get label() {
				return translate(
					'customers.column.total-rentals',
				);
			},
			defaultVisible: true,
			sortable: false, // Computed from customer_rentals view
		},
		{
			id: 'phone',
			get label() {
				return translate('customers.column.phone');
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'street',
			get label() {
				return translate('customers.column.street');
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'postal_code',
			get label() {
				return translate(
					'customers.column.postal-code',
				);
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'city',
			get label() {
				return translate('customers.column.city');
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'renewed_on',
			get label() {
				return translate('customers.column.renewed-on');
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'remark',
			get label() {
				return translate('customers.column.remark');
			},
			defaultVisible: false,
			sortable: true,
		},
	],
	defaultSort: '-iid', // Sort by ID, highest to lowest
};

// ============================================================================
// ITEMS
// ============================================================================

export const itemsColumnConfig: EntityColumnConfig = {
	columns: [
		{
			id: 'iid',
			get label() {
				return translate('items.column.iid');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'images',
			get label() {
				return translate('items.column.images');
			},
			defaultVisible: true,
			sortable: false, // Array field
		},
		{
			id: 'name',
			get label() {
				return translate('items.column.name');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'brand',
			get label() {
				return translate('items.column.brand');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'model',
			get label() {
				return translate('items.column.model');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'deposit',
			get label() {
				return translate('items.column.deposit');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'msrp',
			get label() {
				return translate('items.column.msrp');
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'parts',
			get label() {
				return translate('items.column.parts');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'copies',
			get label() {
				return translate('items.column.copies');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'total_rentals',
			get label() {
				return translate('items.column.total-rentals');
			},
			defaultVisible: true,
			sortable: false, // Stats computed client-side, cannot sort server-side
		},
		{
			id: 'status',
			get label() {
				return translate('items.column.status');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'category',
			get label() {
				return translate('items.column.category');
			},
			defaultVisible: false,
			sortable: false, // Category is an array
		},
		{
			id: 'description',
			get label() {
				return translate('items.column.description');
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'packaging',
			get label() {
				return translate('items.column.packaging');
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'manual',
			get label() {
				return translate('items.column.manual');
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'internal_note',
			get label() {
				return translate('items.column.internal-note');
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'added_on',
			get label() {
				return translate('items.column.added-on');
			},
			defaultVisible: false,
			sortable: true,
		},
	],
	defaultSort: 'name', // Sort by name, A to Z
};

// ============================================================================
// RENTALS
// ============================================================================

export const rentalsColumnConfig: EntityColumnConfig = {
	columns: [
		{
			id: 'customer',
			get label() {
				return translate('rentals.column.customer');
			},
			defaultVisible: true,
			sortable: true,
			sortField: 'customer.firstname',
		},
		{
			id: 'items',
			get label() {
				return translate('rentals.column.items');
			},
			defaultVisible: true,
			sortable: false, // Array field
		},
		{
			id: 'rented_on',
			get label() {
				return translate('rentals.column.rented-on');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'employee',
			get label() {
				return translate('rentals.column.employee');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'deposit',
			get label() {
				return translate('rentals.column.deposit');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'expected_on',
			get label() {
				return translate('rentals.column.expected-on');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'returned_on',
			get label() {
				return translate('rentals.column.returned-on');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'employee_back',
			get label() {
				return translate(
					'rentals.column.employee-back',
				);
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'deposit_back',
			get label() {
				return translate('rentals.column.deposit-back');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'status',
			get label() {
				return translate('rentals.column.status');
			},
			defaultVisible: true,
			sortable: false, // Computed client-side
		},
		{
			id: 'extended_on',
			get label() {
				return translate('rentals.column.extended-on');
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'remark',
			get label() {
				return translate('rentals.column.remark');
			},
			defaultVisible: false,
			sortable: true,
		},
	],
	defaultSort: '-rented_on', // Sort by expected return date, closest to furthest
};

// ============================================================================
// RESERVATIONS
// ============================================================================

export const reservationsColumnConfig: EntityColumnConfig = {
	columns: [
		{
			id: 'otp',
			get label() {
				return translate('reservations.column.otp');
			},
			defaultVisible: true,
			sortable: false,
		},
		{
			id: 'is_new_customer',
			get label() {
				return translate(
					'reservations.column.is-new-customer',
				);
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'customer_name',
			get label() {
				return translate(
					'reservations.column.customer-name',
				);
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'items',
			get label() {
				return translate('reservations.column.items');
			},
			defaultVisible: true,
			sortable: false, // Array field
		},
		{
			id: 'pickup',
			get label() {
				return translate('reservations.column.pickup');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'comments',
			get label() {
				return translate(
					'reservations.column.comments',
				);
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'status',
			get label() {
				return translate('reservations.column.status');
			},
			defaultVisible: true,
			sortable: true,
			sortField: 'done',
		},
		{
			id: 'actions',
			get label() {
				return translate('reservations.column.actions');
			},
			defaultVisible: true,
			sortable: false,
		},
		{
			id: 'on_premises',
			get label() {
				return translate(
					'reservations.column.on-premises',
				);
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'customer_phone',
			get label() {
				return translate(
					'reservations.column.customer-phone',
				);
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'customer_email',
			get label() {
				return translate(
					'reservations.column.customer-email',
				);
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'customer_iid',
			get label() {
				return translate(
					'reservations.column.customer-iid',
				);
			},
			defaultVisible: false,
			sortable: true,
		},
	],
	defaultSort: 'pickup',
};

// ============================================================================
// LOGS
// ============================================================================

export const logsColumnConfig: EntityColumnConfig = {
	columns: [
		{
			id: 'created',
			get label() {
				return translate('logs.column.created');
			},
			defaultVisible: true,
			sortable: true,
		},
		{
			id: 'level',
			get label() {
				return translate('logs.column.level');
			},
			defaultVisible: false,
			sortable: true,
		},
		{
			id: 'method',
			get label() {
				return translate('logs.column.method');
			},
			defaultVisible: true,
			sortable: false, // Field is nested in data object
		},
		{
			id: 'message',
			get label() {
				return translate('logs.column.message');
			},
			defaultVisible: true,
			sortable: false, // Text field, not useful to sort
		},
	],
	defaultSort: '-created', // Sort by created, newest to oldest
};

// ============================================================================
// HELPER FUNCTIONS
// ============================================================================

/** Text header of a list column in the UI language; undefined for icon headers */
export function headerLabel(list: HeaderList, columnId: string) {
	const key = headerLabelKey(list, columnId);
	return key ? translate(key) : undefined;
}
