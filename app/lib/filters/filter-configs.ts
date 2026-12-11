/**
 * Filter configurations for each entity type
 */

import { HighlightColor, RentalStatus } from '@/types';
import { getHighlightColorFilterOptions } from '@/lib/constants/colors';
import { ITEM_STATUS_OPTIONS } from '@/lib/constants/statuses';
import { translate, translatedOptions } from '@/lib/i18n';
import { CATEGORY_OPTIONS } from '@/lib/constants/categories';

export interface FilterOption {
	value: string;
	label: string;
}

export interface FilterConfig {
	id: string;
	label: string;
	type: 'status' | 'date' | 'category' | 'numeric' | 'boolean' | 'text';
	field: string;
	options?: FilterOption[];
	placeholder?: string;
	min?: number;
	max?: number;
}

export interface EntityFilterConfig {
	/** Search fields for text search */
	searchFields: string[];

	/**
	 * Fields and relation paths that hold several values: multi-select fields
	 * and paths through multi-relations (e.g. `items.name`). On relation paths
	 * PocketBase applies plain operators to ALL related records, so search and
	 * filters use the any-of forms (`?=`, `?~`). A bare multi-select resolves to
	 * its raw JSON text, so category filters compare element-wise via `:each`.
	 */
	multiValueFields?: string[];

	/** Available status filters */
	statusFilters?: FilterConfig[];

	/** Available date filters */
	dateFilters?: FilterConfig[];

	/** Available category filters */
	categoryFilters?: FilterConfig[];

	/** Available numeric filters */
	numericFilters?: FilterConfig[];

	/** Available text filters */
	textFilters?: FilterConfig[];
}

// ============================================================================
// CUSTOMERS
// ============================================================================

export const customersFilterConfig: EntityFilterConfig = {
	searchFields: ['firstname', 'lastname', 'iid'],

	// Labels are getters: translated when shown, not when the module loads
	dateFilters: [
		{
			id: 'registered_on',
			get label() {
				return translate(
					'customers.filter.registered-on',
				);
			},
			type: 'date',
			field: 'registered_on',
			get placeholder() {
				return translate(
					'customers.filter.choose-date',
				);
			},
		},
		{
			id: 'renewed_on',
			get label() {
				return translate('customers.filter.renewed-on');
			},
			type: 'date',
			field: 'renewed_on',
			get placeholder() {
				return translate(
					'customers.filter.choose-date',
				);
			},
		},
	],

	categoryFilters: [
		{
			id: 'newsletter',
			get label() {
				return translate('customers.filter.newsletter');
			},
			type: 'boolean',
			field: 'newsletter',
			options: translatedOptions(
				['true', 'false'],
				(value) =>
					value === 'true'
						? 'common.yes'
						: 'common.no',
			),
		},
		{
			id: 'highlight_color',
			get label() {
				return translate('customers.filter.highlight');
			},
			type: 'category',
			field: 'highlight_color',
			options: getHighlightColorFilterOptions({
				[HighlightColor.Green]:
					'customers.filter.highlight-green',
			}),
		},
	],
};

// ============================================================================
// ITEMS
// ============================================================================

export const itemsFilterConfig: EntityFilterConfig = {
	searchFields: ['name', 'brand', 'iid', 'synonyms'],

	multiValueFields: ['category'],

	statusFilters: [
		{
			id: 'status',
			get label() {
				return translate('items.filter.status');
			},
			type: 'status',
			field: 'status',
			options: ITEM_STATUS_OPTIONS,
		},
	],

	categoryFilters: [
		{
			id: 'category',
			get label() {
				return translate('items.filter.category');
			},
			type: 'category',
			field: 'category',
			options: CATEGORY_OPTIONS, // Uses German category names as stored in PocketBase
		},
		{
			id: 'highlight_color',
			get label() {
				return translate(
					'items.filter.highlight-color',
				);
			},
			type: 'category',
			field: 'highlight_color',
			options: getHighlightColorFilterOptions(),
		},
	],

	dateFilters: [
		{
			id: 'added_on',
			get label() {
				return translate('items.filter.added-on');
			},
			type: 'date',
			field: 'added_on',
			get placeholder() {
				return translate(
					'filters.placeholder.choose-date',
				);
			},
		},
	],

	numericFilters: [
		{
			id: 'deposit',
			get label() {
				return translate('items.filter.deposit');
			},
			type: 'numeric',
			field: 'deposit',
			get placeholder() {
				return translate('filters.placeholder.amount');
			},
			min: 0,
			max: 1000,
		},
		{
			id: 'copies',
			get label() {
				return translate('items.filter.copies');
			},
			type: 'numeric',
			field: 'copies',
			get placeholder() {
				return translate('filters.placeholder.count');
			},
			min: 0,
			max: 100,
		},
	],
};

// ============================================================================
// RENTALS
// ============================================================================

export const rentalsFilterConfig: EntityFilterConfig = {
	searchFields: [
		'customer.firstname',
		'customer.lastname',
		'customer.iid',
		'items.iid',
		'items.name',
	],

	multiValueFields: ['items.iid', 'items.name'],

	statusFilters: [
		{
			id: 'status',
			get label() {
				return translate('rentals.filter.status');
			},
			type: 'status',
			field: '__computed_status__', // Translated to date conditions in buildPocketBaseFilter
			// "Teilweise zurück" depends on returned_items (a JSON object) compared
			// with requested_copies per item, which has no reliable PocketBase filter
			// equivalent, so it isn't offered as a filter.
			options: translatedOptions(
				Object.values(RentalStatus).filter(
					(status) =>
						status !==
						RentalStatus.PartiallyReturned,
				),
				(status) => `status.rental.${status}`,
			),
		},
	],

	dateFilters: [
		{
			id: 'rented_on',
			get label() {
				return translate('rentals.filter.rented-on');
			},
			type: 'date',
			field: 'rented_on',
			get placeholder() {
				return translate(
					'filters.placeholder.choose-date',
				);
			},
		},
		{
			id: 'expected_on',
			get label() {
				return translate('rentals.filter.expected-on');
			},
			type: 'date',
			field: 'expected_on',
			get placeholder() {
				return translate(
					'filters.placeholder.choose-date',
				);
			},
		},
		{
			id: 'returned_on',
			get label() {
				return translate('rentals.filter.returned-on');
			},
			type: 'date',
			field: 'returned_on',
			get placeholder() {
				return translate(
					'filters.placeholder.choose-date',
				);
			},
		},
	],

	numericFilters: [
		{
			id: 'deposit',
			get label() {
				return translate('rentals.filter.deposit');
			},
			type: 'numeric',
			field: 'deposit',
			get placeholder() {
				return translate('filters.placeholder.amount');
			},
			min: 0,
			max: 1000,
		},
	],

	textFilters: [
		{
			id: 'employee',
			get label() {
				return translate('rentals.filter.employee');
			},
			type: 'text',
			field: 'employee',
			get placeholder() {
				return translate(
					'filters.placeholder.enter-name',
				);
			},
		},
		{
			id: 'employee_back',
			get label() {
				return translate(
					'rentals.filter.employee-back',
				);
			},
			type: 'text',
			field: 'employee_back',
			get placeholder() {
				return translate(
					'filters.placeholder.enter-name',
				);
			},
		},
	],
};

// ============================================================================
// RESERVATIONS
// ============================================================================

export const reservationsFilterConfig: EntityFilterConfig = {
	searchFields: [
		'customer_name',
		'customer_iid',
		'otp',
		'items.iid',
		'items.name',
	],

	multiValueFields: ['items.iid', 'items.name'],

	statusFilters: [
		{
			id: 'done',
			get label() {
				return translate('reservations.filter.done');
			},
			type: 'boolean',
			field: 'done',
			options: translatedOptions(
				['false', 'true'],
				(value) =>
					value === 'true'
						? 'reservations.filter.done-true'
						: 'reservations.filter.done-false',
			),
		},
	],

	categoryFilters: [
		{
			id: 'is_new_customer',
			get label() {
				return translate(
					'reservations.filter.is-new-customer',
				);
			},
			type: 'boolean',
			field: 'is_new_customer',
			options: translatedOptions(
				['true', 'false'],
				(value) =>
					value === 'true'
						? 'reservations.filter.new-customer-true'
						: 'reservations.filter.new-customer-false',
			),
		},
	],

	dateFilters: [
		{
			id: 'pickup',
			get label() {
				return translate('reservations.filter.pickup');
			},
			type: 'date',
			field: 'pickup',
			get placeholder() {
				return translate(
					'filters.placeholder.choose-date',
				);
			},
		},
	],
};

// ============================================================================
// LOGS
// ============================================================================

export const logsFilterConfig: EntityFilterConfig = {
	searchFields: ['message'],

	statusFilters: [
		{
			id: 'level',
			get label() {
				return translate('logs.filter.level');
			},
			type: 'status',
			field: 'level',
			options: translatedOptions(
				['0', '4', '8'],
				(value) =>
					`logs.level.${({ '0': 'info', '4': 'warn', '8': 'error' } as const)[value]}`,
			),
		},
	],

	categoryFilters: [
		{
			id: 'request_method',
			get label() {
				return translate('logs.filter.request-method');
			},
			type: 'category',
			field: 'data.method',
			options: [
				{ value: 'GET', label: 'GET' },
				{ value: 'POST', label: 'POST' },
				{ value: 'PATCH', label: 'PATCH' },
				{ value: 'PUT', label: 'PUT' },
				{ value: 'DELETE', label: 'DELETE' },
				{
					value: '__none__',
					get label() {
						return translate(
							'logs.filter.method-none',
						);
					},
				},
			],
		},
	],

	dateFilters: [
		{
			id: 'created',
			get label() {
				return translate('logs.filter.created');
			},
			type: 'date',
			field: 'created',
			get placeholder() {
				return translate(
					'filters.placeholder.choose-date',
				);
			},
		},
	],
};

// ============================================================================
// HELPER FUNCTIONS
// ============================================================================
