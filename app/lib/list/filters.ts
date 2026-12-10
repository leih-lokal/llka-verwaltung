/**
 * Filter state of a list page (port of hooks/use-filters.ts and
 * lib/filters/filter-utils.ts). Filters are applied to records in memory.
 */

import { tracked } from '@glimmer/tracking';
import { addDays } from 'date-fns';
import {
	dateToLocalString,
	localStringToDate,
	toBusinessDay,
} from '@/lib/utils/formatting';
import { currentLocale, translate, translatedRecord } from '@/lib/i18n';
import type {
	EntityFilterConfig,
	FilterConfig,
} from '@/lib/filters/filter-configs';

export interface ActiveFilter {
	id: string;
	type: 'status' | 'date' | 'category' | 'numeric' | 'boolean' | 'text';
	field: string;
	operator: string;
	/**
	 * Date filters hold either a fixed [start, end] range or a DatePreset
	 * ('today', …) that is resolved to dates each time the filter is applied.
	 * Boolean filters hold true/false or the strings 'true'/'false'.
	 */
	value: string | number | boolean | [string, string] | [number, number];
	label: string;
	exclude?: boolean;
}

export type ListEntity =
	'customers' | 'items' | 'rentals' | 'reservations' | 'logs';

/** Relative date ranges offered as quick filters */
export type DatePreset = 'today' | 'yesterday' | 'this_week' | 'last_week';

export const DATE_PRESETS: readonly DatePreset[] = [
	'today',
	'yesterday',
	'this_week',
	'last_week',
];

/** Chip/button labels of the date presets, in the UI language */
export const DATE_PRESET_LABELS = translatedRecord(
	'filters.preset',
	DATE_PRESETS,
);

/**
 * German preset labels as older versions stored them inside chip labels;
 * only used to migrate those chips (see migrateStoredFilters).
 */
const LEGACY_PRESET_LABELS: Record<DatePreset, string> = {
	today: 'Heute',
	yesterday: 'Gestern',
	this_week: 'Diese Woche',
	last_week: 'Letzte Woche',
};

export function isDatePreset(value: unknown): value is DatePreset {
	return (
		typeof value === 'string' &&
		(DATE_PRESETS as readonly string[]).includes(value)
	);
}

/**
 * Local calendar days (YYYY-MM-DD, inclusive) covered by a date preset on the
 * day of `now`. Weeks run Monday to Sunday.
 */
export function getDatePresetRange(
	preset: DatePreset,
	now: Date = new Date(),
): { start: string; end: string } {
	const today = new Date(
		now.getFullYear(),
		now.getMonth(),
		now.getDate(),
	);
	// getDay() is 0 for Sunday
	const sinceMonday = (today.getDay() + 6) % 7;

	switch (preset) {
		case 'today':
			return {
				start: dateToLocalString(today),
				end: dateToLocalString(today),
			};
		case 'yesterday': {
			const day = addDays(today, -1);
			return {
				start: dateToLocalString(day),
				end: dateToLocalString(day),
			};
		}
		case 'this_week': {
			const monday = addDays(today, -sinceMonday);
			return {
				start: dateToLocalString(monday),
				end: dateToLocalString(addDays(monday, 6)),
			};
		}
		case 'last_week': {
			const monday = addDays(today, -sinceMonday - 7);
			return {
				start: dateToLocalString(monday),
				end: dateToLocalString(addDays(monday, 6)),
			};
		}
	}
}

/** A chip without its id and label: what the label is built from */
export type FilterSpec = Omit<ActiveFilter, 'id' | 'label'>;

/**
 * Chip label of a filter in the UI language ("Status: NICHT Gelöscht",
 * "Ausgeliehen: Diese Woche"). Built from the field's config each time, so
 * stored chips follow a language switch; never parse it back.
 */
export function chipLabel(filter: FilterSpec, config: FilterConfig): string {
	const value = filter.value;
	let text: string;
	if (Array.isArray(value)) {
		const [from, to] =
			filter.type === 'date'
				? // Date-only values are calendar days: parse them as
					// local dates, not UTC, or they shift west of UTC
					value.map((day) =>
						localStringToDate(
							String(day),
						).toLocaleDateString(
							currentLocale(),
						),
					)
				: value.map(String);
		text = translate('filters.chip.range', { from, to });
	} else if (filter.type === 'date' && isDatePreset(value)) {
		text = DATE_PRESET_LABELS[value];
	} else {
		text =
			config.options?.find((o) => o.value === String(value))
				?.label ?? String(value);
	}
	return translate(
		filter.exclude ? 'filters.chip.excluded' : 'filters.chip.value',
		{ field: config.label, value: text },
	);
}

/** Config of the field a filter works on, if the entity still offers it */
function findFieldConfig(
	config: EntityFilterConfig,
	field: string,
): FilterConfig | undefined {
	return [
		config.statusFilters,
		config.categoryFilters,
		config.dateFilters,
		config.numericFilters,
		config.textFilters,
	]
		.flatMap((group) => group ?? [])
		.find((c) => c.field === field);
}

export function generateFilterId(
	filter: Omit<ActiveFilter, 'id' | 'label'>,
): string {
	const excludePrefix = filter.exclude ? 'exclude-' : '';
	return `${excludePrefix}${filter.type}-${filter.field}-${String(filter.value)}`;
}

/** Field name of the computed rental status in rentalsFilterConfig */
const RENTAL_STATUS_FIELD = '__computed_status__';

type AnyRecord = Record<string, unknown>;

/**
 * Values of a field or relation path (`customer.firstname`, `items.name`) of
 * a record. Relations are read from `expand`; arrays are flattened.
 */
export function resolveFieldValues(record: unknown, field: string): unknown[] {
	let current: unknown[] = [record];
	for (const segment of field.split('.')) {
		current = current.flatMap((node) => {
			if (node === null || typeof node !== 'object')
				return [];
			const object = node as AnyRecord;
			const expanded = (
				object['expand'] as AnyRecord | undefined
			)?.[segment];
			const value = expanded ?? object[segment];
			return Array.isArray(value)
				? (value as unknown[])
				: [value];
		});
	}
	return current;
}

/** Rental status as the list filter defines it: by dates only */
function rentalStatusByDates(record: unknown): string {
	const rental = record as { returned_on?: string; expected_on?: string };
	const today = toBusinessDay(new Date());
	if (rental.returned_on) {
		return toBusinessDay(rental.returned_on) === today
			? 'returned_today'
			: 'returned';
	}
	// no due date is not overdue; the badge (calculateRentalStatus) says active too
	if (!rental.expected_on) return 'active';
	const expected = toBusinessDay(rental.expected_on);
	if (expected < today) return 'overdue';
	return expected === today ? 'due_today' : 'active';
}

export interface MatchOptions {
	/**
	 * Values of a field the default lookup can't find (for example a relation
	 * that is not expanded on the record). Return undefined to use the default.
	 */
	getFieldValues?: (
		record: unknown,
		field: string,
	) => unknown[] | undefined;
}

function isEmpty(value: unknown) {
	return value === '' || value === null || value === undefined;
}

function toBoolean(value: unknown): boolean {
	return value === true || value === 'true';
}

function toText(value: unknown): string {
	if (typeof value === 'string') return value;
	if (typeof value === 'number' || typeof value === 'boolean') {
		return String(value);
	}
	return Array.isArray(value) ? value.join(' ') : '';
}

function containsText(value: unknown, term: string) {
	return (
		!isEmpty(value) &&
		toText(value).toLowerCase().includes(term.toLowerCase())
	);
}

function compareNumber(value: number, operator: string, other: number) {
	switch (operator) {
		case '=':
			return value === other;
		case '!=':
			return value !== other;
		case '>':
			return value > other;
		case '<':
			return value < other;
		case '>=':
			return value >= other;
		case '<=':
			return value <= other;
		default:
			return false;
	}
}

function matchesFilter(values: unknown[], filter: ActiveFilter): boolean {
	switch (filter.type) {
		case 'status':
			return values.some(
				(v) => String(v) === String(filter.value),
			);

		case 'category':
			return filter.value === '__none__'
				? values.every(isEmpty)
				: values.some((v) => v === filter.value);

		case 'boolean':
			return values.some(
				(v) => Boolean(v) === toBoolean(filter.value),
			);

		case 'date': {
			const range = Array.isArray(filter.value)
				? {
						start: String(filter.value[0]),
						end: String(filter.value[1]),
					}
				: isDatePreset(filter.value)
					? getDatePresetRange(filter.value)
					: null;
			// An unusable value adds no condition, as in the React filter builder
			if (!range) return !filter.exclude;
			return values.some((v) => {
				const day = toBusinessDay(v as string);
				return (
					day !== '' &&
					day >= range.start &&
					day <= range.end
				);
			});
		}

		case 'numeric':
			return values.some((v) => {
				if (isEmpty(v)) return false;
				const number = Number(v);
				if (Array.isArray(filter.value)) {
					const [min, max] = filter.value as [
						number,
						number,
					];
					return number >= min && number <= max;
				}
				return compareNumber(
					number,
					filter.operator,
					Number(filter.value),
				);
			});

		case 'text':
			return values.some((v) =>
				containsText(v, String(filter.value)),
			);
	}
}

function matchesSearch(
	record: unknown,
	searchQuery: string,
	config: EntityFilterConfig,
	valuesOf: (field: string) => unknown[],
): boolean {
	if (!searchQuery.trim()) return true;
	const isIidField = (field: string) =>
		field === 'iid' || field.endsWith('.iid');

	// 37** matches the iids 3700–3799: each * is one digit
	const wildcardMatch = searchQuery.match(/^(\d+)(\*+)$/);
	// Leading zeros are ignored: 0451 finds 451
	const numericMatch = searchQuery.match(/^0*(\d+)$/);

	return config.searchFields.some((field) => {
		const values = valuesOf(field);
		if (wildcardMatch && isIidField(field)) {
			const multiplier = Math.pow(
				10,
				wildcardMatch[2].length,
			);
			const min = parseInt(wildcardMatch[1], 10) * multiplier;
			const max = min + multiplier - 1;
			return values.some(
				(v) => Number(v) >= min && Number(v) <= max,
			);
		}
		if (wildcardMatch) {
			return values.some((v) =>
				containsText(v, wildcardMatch[1]),
			);
		}
		if (numericMatch && isIidField(field)) {
			return values.some(
				(v) =>
					Number(v) ===
					parseInt(numericMatch[1], 10),
			);
		}
		return values.some((v) => containsText(v, searchQuery));
	});
}

/**
 * Whether a record passes the search query and the active filters. Included
 * filters of the same field are alternatives (OR); different fields and all
 * excluded filters must hold together (AND).
 */
export function matchesFilters(
	record: unknown,
	filters: ActiveFilter[],
	searchQuery: string,
	config: EntityFilterConfig,
	options: MatchOptions = {},
): boolean {
	const valuesOf = (field: string) =>
		options.getFieldValues?.(record, field) ??
		(field === RENTAL_STATUS_FIELD
			? [rentalStatusByDates(record)]
			: resolveFieldValues(record, field));

	if (!matchesSearch(record, searchQuery, config, valuesOf)) return false;

	const includedByField = new Map<string, ActiveFilter[]>();
	for (const filter of filters) {
		if (filter.exclude) {
			if (matchesFilter(valuesOf(filter.field), filter))
				return false;
		} else {
			includedByField.set(filter.field, [
				...(includedByField.get(filter.field) ?? []),
				filter,
			]);
		}
	}

	for (const [field, fieldFilters] of includedByField) {
		const values = valuesOf(field);
		if (
			!fieldFilters.some((filter) =>
				matchesFilter(values, filter),
			)
		) {
			return false;
		}
	}
	return true;
}

function compareValues(a: unknown, b: unknown): number {
	if (isEmpty(a) || isEmpty(b))
		return Number(!isEmpty(a)) - Number(!isEmpty(b));
	if (typeof a === 'number' && typeof b === 'number') return a - b;
	if (typeof a === 'boolean' && typeof b === 'boolean') {
		return Number(a) - Number(b);
	}
	return toText(a).localeCompare(toText(b), 'de');
}

/**
 * Sorted copy of records by a PocketBase-style sort string: a field or
 * relation path, with a leading `-` for descending (`-iid`,
 * `customer.firstname`).
 */
export function sortRecords<T>(records: readonly T[], sortField: string): T[] {
	const descending = sortField.startsWith('-');
	const field = descending ? sortField.slice(1) : sortField;
	const sorted = [...records].sort((a, b) =>
		compareValues(
			resolveFieldValues(a, field)[0],
			resolveFieldValues(b, field)[0],
		),
	);
	return descending ? sorted.reverse() : sorted;
}

/** Types whose filters are picked from a config's options (and may change there) */
const OPTION_FILTER_TYPES: ReadonlyArray<ActiveFilter['type']> = [
	'status',
	'category',
	'boolean',
];

/**
 * Bring filters persisted by older versions up to date: quick date chips
 * stored as fixed dates become presets again, option filters take the
 * config's type, and filters whose option was removed are dropped.
 */
function migrateStoredFilters(
	stored: ActiveFilter[],
	config: EntityFilterConfig,
): ActiveFilter[] {
	const optionConfigs = new Map<string, FilterConfig>();
	[config.statusFilters, config.categoryFilters].forEach((group) =>
		group?.forEach((c) => optionConfigs.set(c.field, c)),
	);
	const presetByLabel = new Map(
		(
			Object.entries(LEGACY_PRESET_LABELS) as [
				DatePreset,
				string,
			][]
		).map(([preset, label]) => [label, preset]),
	);

	const migrated = stored.flatMap((filter) => {
		let next = filter;
		if (filter.type === 'date' && Array.isArray(filter.value)) {
			// Quick filter labels are "<field label>: <preset label>"
			const preset = presetByLabel.get(
				filter.label.slice(
					filter.label.lastIndexOf(': ') + 2,
				),
			);
			if (preset) next = { ...filter, value: preset };
		}
		const optionConfig = optionConfigs.get(filter.field);
		if (optionConfig && OPTION_FILTER_TYPES.includes(filter.type)) {
			if (
				!optionConfig.options?.some(
					(o) => o.value === String(filter.value),
				)
			) {
				return [];
			}
			if (optionConfig.type !== filter.type) {
				next = { ...next, type: optionConfig.type };
			}
		}
		return [
			next === filter
				? filter
				: { ...next, id: generateFilterId(next) },
		];
	});

	return migrated.filter(
		(filter, index) =>
			migrated.findIndex((f) => f.id === filter.id) === index,
	);
}

export interface ListFiltersOptions {
	/** Entity type for the localStorage key */
	entity: ListEntity;
	config: EntityFilterConfig;
	/** Enable localStorage persistence (default true) */
	persist?: boolean;
	/** Filters applied on first load, when localStorage is empty */
	defaultFilters?: FilterSpec[];
	/** See MatchOptions.getFieldValues */
	getFieldValues?: MatchOptions['getFieldValues'];
}

export class ListFilters {
	@tracked activeFilters: ActiveFilter[];
	@tracked isFilterPopoverOpen = false;

	private readonly storageKey: string;
	private readonly persist: boolean;
	private readonly options: ListFiltersOptions;

	constructor(options: ListFiltersOptions) {
		this.options = options;
		this.persist = options.persist ?? true;
		this.storageKey = `filters_${options.entity}`;
		this.activeFilters = this.load().map((filter) =>
			this.withLabel(filter),
		);
	}

	/**
	 * The filter with its chip label rebuilt in the UI language. A stored
	 * filter whose field the list no longer offers keeps its stored label
	 * (in the language it was saved in); default filters come without one.
	 */
	private withLabel<T extends FilterSpec>(
		filter: T,
	): T & { label: string } {
		const fieldConfig = findFieldConfig(
			this.options.config,
			filter.field,
		);
		const stored = 'label' in filter ? String(filter.label) : '';
		return {
			...filter,
			label: fieldConfig
				? chipLabel(filter, fieldConfig)
				: stored,
		};
	}

	private load(): ActiveFilter[] {
		if (!this.persist) return [];
		try {
			const stored = localStorage.getItem(this.storageKey);
			if (stored) {
				return migrateStoredFilters(
					JSON.parse(stored) as ActiveFilter[],
					this.options.config,
				);
			}
			return (this.options.defaultFilters ?? []).map((f) => ({
				...f,
				id: generateFilterId(f),
				label: '',
			}));
		} catch (error) {
			console.error(
				'Failed to load filters from localStorage:',
				error,
			);
			return [];
		}
	}

	private store(filters: ActiveFilter[]) {
		this.activeFilters = filters;
		if (!this.persist) return;
		try {
			localStorage.setItem(
				this.storageKey,
				JSON.stringify(filters),
			);
		} catch (error) {
			console.error(
				'Failed to save filters to localStorage:',
				error,
			);
		}
	}

	get filterCount() {
		return this.activeFilters.length;
	}

	addFilter = (filter: FilterSpec) => {
		const id = generateFilterId(filter);
		if (this.activeFilters.some((f) => f.id === id)) return;
		this.store([
			...this.activeFilters,
			this.withLabel({ ...filter, id }),
		]);
	};

	removeFilter = (filterId: string) => {
		this.store(this.activeFilters.filter((f) => f.id !== filterId));
	};

	clearAllFilters = () => {
		this.store([]);
	};

	setIsFilterPopoverOpen = (open: boolean) => {
		this.isFilterPopoverOpen = open;
	};

	toggleFilterPopover = () => {
		this.isFilterPopoverOpen = !this.isFilterPopoverOpen;
	};

	/** Whether a record passes the search query and the active filters */
	matches = (record: unknown, searchQuery = ''): boolean =>
		matchesFilters(
			record,
			this.activeFilters,
			searchQuery,
			this.options.config,
			{ getFieldValues: this.options.getFieldValues },
		);
}
