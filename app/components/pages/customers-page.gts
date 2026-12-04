/**
 * Customers page
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import type RouterService from '@ember/routing/router-service';
import { service } from '@ember/service';
import { modifier } from 'ember-modifier';
import { eq } from 'ember-truth-helpers';
import { t } from 'ember-intl';
import { CustomerDetailSheet } from '@/components/detail-sheets/customer-detail-sheet';
import { FilterPopover } from '@/components/search/filter-popover';
import { SearchBar } from '@/components/search/search-bar';
import { ColumnSelector } from '@/components/table/column-selector';
import { EmptyState } from '@/components/table/empty-state';
import { HighlightMarker } from '@/components/table/highlight-marker';
import { RowOpenButton } from '@/components/table/row-open-button';
import { SortableHeader, ariaSort } from '@/components/table/sortable-header';
import { Button } from '@/components/ui/button';
import {
	CUSTOMER_HIGHLIGHT_MEANINGS,
	getHighlightColorClasses,
} from '@/lib/constants/colors';
import { buildListFilter } from '@/lib/customers/list-filter';
import { customersFilterConfig } from '@/lib/filters/filter-configs';
import { buildRecordInListFilter } from '@/lib/filters/filter-utils';
import { ColumnVisibility, ListSort } from '@/lib/list/column-visibility';
import { ListFilters, type ActiveFilter } from '@/lib/list/filters';
import { watchListQueryParams } from '@/lib/list/query-params';
import { collections } from '@/lib/pocketbase/client';
import { subscribeRealtime } from '@/lib/pocketbase/realtime-subscription';
import { customersColumnConfig } from '@/lib/tables/column-configs';
import { cn } from '@/lib/utils';
import { currentLocale, translate } from '@/lib/i18n';
import { enrichCustomersWithStats } from '@/lib/utils/customer-stats';
import { HighlightColor, type Customer, type CustomerWithStats } from '@/types';
import History from '~icons/lucide/rotate-ccw-clock';
import Mail from '~icons/lucide/mail';
import Package from '~icons/lucide/package';
import Plus from '~icons/lucide/plus';

/** Columns that can carry the row's open button, by preference */
const OPEN_BUTTON_COLUMNS = ['iid', 'name'];

/** Columns with a text header (customers.column.*); the others show an icon */
const TEXT_HEADER_COLUMNS = new Set([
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
]);

function headerLabel(id: string) {
	return TEXT_HEADER_COLUMNS.has(id)
		? translate(`customers.column.${id.replace(/_/g, '-')}`)
		: undefined;
}

const SEARCH_DEBOUNCE_MS = 500;
const PER_PAGE = 50;

function paddedIid(customer: Customer) {
	return String(customer.iid).padStart(4, '0');
}

function openLabel(customer: Customer) {
	return translate('customers.list.open-row', {
		iid: paddedIid(customer),
		name: `${customer.firstname} ${customer.lastname}`,
	});
}

function localDate(value?: string) {
	return value
		? new Date(value).toLocaleDateString(currentLocale())
		: '—';
}

function rowClass(customer: Customer) {
	return `hover:bg-muted/50 transition-colors cursor-pointer ${
		customer.highlight_color &&
		customer.highlight_color !== HighlightColor.Green
			? `border-b-4 ${
					getHighlightColorClasses(
						customer.highlight_color,
					)?.rowBorder ?? 'border-b-blue-500'
				}`
			: 'border-b'
	}`;
}

export class CustomersPage extends Component {
	@service declare router: RouterService;

	@tracked customers: CustomerWithStats[] = [];
	@tracked isLoading = true;
	@tracked isLoadingMore = false;
	@tracked isLoadingStats = false;
	@tracked error: string | null = null;
	@tracked currentPage = 1;
	@tracked hasMore = true;
	@tracked searchQuery = '';
	@tracked debouncedSearch = '';
	@tracked selectedCustomer: Customer | null = null;
	@tracked isSheetOpen = false;

	filters = new ListFilters({
		entity: 'customers',
		config: customersFilterConfig,
	});
	columns = new ColumnVisibility({
		entity: 'customers',
		config: customersColumnConfig,
	});
	sort = new ListSort(customersColumnConfig);

	private searchTimer?: ReturnType<typeof setTimeout>;
	// Bumped by every list request so responses of superseded ones are dropped
	private requestId = 0;
	// A disabled input loses focus; the React search bar restores it itself
	private searchInput: HTMLInputElement | null = null;

	constructor(owner: Owner, args: object) {
		super(owner, args);

		subscribeRealtime<Customer>(this, 'customer', {
			onCreated: async (customer) => {
				try {
					if (!(await this.isListed(customer.id)))
						return;
					const enriched = (
						await enrichCustomersWithStats([
							customer,
						])
					)[0];
					if (!enriched || this.isGone) return;
					if (
						this.customers.some(
							(c) =>
								c.id ===
								customer.id,
						)
					)
						return;
					this.customers = [
						enriched,
						...this.customers,
					];
				} catch (err) {
					console.error(
						'Error handling created customer:',
						err,
					);
				}
			},
			onUpdated: async (customer) => {
				try {
					// Drop it if it no longer matches the filters
					if (
						!(await this.isListed(
							customer.id,
						))
					) {
						if (!this.isGone)
							this.removeFromList(
								customer.id,
							);
						return;
					}
					const enriched = (
						await enrichCustomersWithStats([
							customer,
						])
					)[0];
					if (!enriched || this.isGone) return;
					this.customers = this.customers.map(
						(c) =>
							c.id === customer.id
								? enriched
								: c,
					);
				} catch (err) {
					console.error(
						'Error handling updated customer:',
						err,
					);
				}
			},
			onDeleted: (customer) =>
				this.removeFromList(customer.id),
			// Changes missed while paused or disconnected
			onResubscribe: () => this.reloadFirstPage(),
		});

		watchListQueryParams(this, this.router, 'customers', {
			onNew: this.newCustomer,
			onOpen: (id) => void this.openById(id),
		});

		this.reloadFirstPage();
	}

	willDestroy() {
		super.willDestroy();
		clearTimeout(this.searchTimer);
	}

	private get isGone() {
		return isDestroying(this) || isDestroyed(this);
	}

	private get listFilter() {
		return buildListFilter(
			this.filters.activeFilters,
			this.debouncedSearch,
			customersFilterConfig,
		);
	}

	// Whether a customer matches the current search and filters
	private async isListed(id: string) {
		const result = await collections
			.customers()
			.getList<Customer>(1, 1, {
				filter: buildRecordInListFilter(
					id,
					this.listFilter,
				),
				fields: 'id',
				skipTotal: true,
			});
		return result.items.length > 0;
	}

	private removeFromList(id: string) {
		this.customers = this.customers.filter((c) => c.id !== id);
	}

	private async openById(id: string) {
		try {
			const customer = await collections
				.customers()
				.getOne<Customer>(id);
			if (this.isGone) return;
			this.openCustomer(customer);
		} catch (err) {
			console.error('Failed to load customer:', err);
		}
	}

	fetchCustomers = async (page: number) => {
		const requestId = ++this.requestId;
		const isStale = () =>
			this.isGone || requestId !== this.requestId;

		try {
			const isInitialLoad = page === 1;
			if (isInitialLoad) {
				if (
					document.activeElement instanceof
					HTMLInputElement
				) {
					this.searchInput =
						document.activeElement;
				}
				this.isLoading = true;
			} else {
				this.isLoadingMore = true;
			}

			const result = await collections
				.customers()
				.getList<Customer>(page, PER_PAGE, {
					sort: this.sort.sortField,
					filter: this.listFilter,
					skipTotal: true,
				});
			if (isStale()) return;

			this.isLoadingStats = true;
			const enrichedCustomers =
				await enrichCustomersWithStats(result.items);
			if (isStale()) return;
			this.isLoadingStats = false;

			this.customers = isInitialLoad
				? enrichedCustomers
				: [...this.customers, ...enrichedCustomers];
			this.hasMore = result.items.length === PER_PAGE;
			this.currentPage = page + 1;
			this.error = null;
		} catch (err) {
			if (isStale()) return;
			console.error('Error fetching customers:', err);
			this.error =
				err instanceof Error
					? err.message
					: translate(
							'customers.list.load-error',
						);
		} finally {
			if (!isStale()) {
				this.isLoading = false;
				this.isLoadingMore = false;
				this.isLoadingStats = false;
				const input = this.searchInput;
				this.searchInput = null;
				// after the render that enables the input again
				requestAnimationFrame(() => {
					if (
						document.activeElement ===
						document.body
					)
						input?.focus();
				});
			}
		}
	};

	// Start over at page 1. Also how the realtime subscription catches up.
	reloadFirstPage = () => {
		this.customers = [];
		this.currentPage = 1;
		this.hasMore = true;
		void this.fetchCustomers(1);
	};

	// Runs again when an argument changes, so a sentinel that is still in view
	// after a page has loaded requests the next page
	observeEnd = modifier(
		(
			element: HTMLElement,
			[page, hasMore, isLoadingMore]: [
				number,
				boolean,
				boolean,
			],
		) => {
			const observer = new IntersectionObserver(
				(entries) => {
					if (
						entries[0]?.isIntersecting &&
						hasMore &&
						!isLoadingMore
					) {
						void this.fetchCustomers(page);
					}
				},
				{ threshold: 0.1 },
			);
			observer.observe(element);
			return () => observer.disconnect();
		},
	);

	// Filter and sort changes reload the list, as the React effect does
	private reloadIfFiltersChanged(change: () => void) {
		const before = this.filters.activeFilters;
		change();
		if (this.filters.activeFilters !== before)
			this.reloadFirstPage();
	}

	addFilter = (filter: Omit<ActiveFilter, 'id'>) =>
		this.reloadIfFiltersChanged(() =>
			this.filters.addFilter(filter),
		);

	removeFilter = (filterId: string) =>
		this.reloadIfFiltersChanged(() =>
			this.filters.removeFilter(filterId),
		);

	clearAllFilters = () =>
		this.reloadIfFiltersChanged(() =>
			this.filters.clearAllFilters(),
		);

	toggleSort = (columnId: string) => {
		const before = this.sort.sortField;
		this.sort.toggle(columnId);
		if (this.sort.sortField !== before) this.reloadFirstPage();
	};

	get headerCells() {
		return this.columns.orderedVisibleColumns.map((id) => {
			const direction = this.sort.direction(id);
			return {
				id,
				label: headerLabel(id),
				direction,
				ariaSort: ariaSort(direction),
			};
		});
	}

	// The row's open button goes into the first of these columns that is shown
	get openColumnId() {
		return OPEN_BUTTON_COLUMNS.find((id) =>
			this.columns.visibleColumns.includes(id),
		);
	}

	get headerCellClass() {
		return cn('px-4 py-2 text-left', this.columns.dividerClass);
	}

	cellClass = (classes: string) => cn(classes, this.columns.dividerClass);

	setSearchQuery = (value: string) => {
		this.searchQuery = value;
		clearTimeout(this.searchTimer);
		this.searchTimer = setTimeout(() => {
			if (this.debouncedSearch === value) return;
			this.debouncedSearch = value;
			this.reloadFirstPage();
		}, SEARCH_DEBOUNCE_MS);
	};

	openCustomer = (customer: Customer) => {
		this.selectedCustomer = customer;
		this.isSheetOpen = true;
	};

	newCustomer = () => {
		this.selectedCustomer = null;
		this.isSheetOpen = true;
	};

	setSheetOpen = (open: boolean) => {
		this.isSheetOpen = open;
	};

	<template>
		<div class="h-full flex flex-col">
			<div
				class="border-b-2 border-primary bg-background p-4"
			>
				<div class="flex gap-2">
					<Button
						@size="sm"
						@class="h-10"
						{{on "click" this.newCustomer}}
					>
						<Plus class="size-4 mr-2" />
						{{t "common.new"}}
					</Button>
					<FilterPopover
						@open={{this.filters.isFilterPopoverOpen}}
						@onOpenChange={{this.filters.setIsFilterPopoverOpen}}
						@dateFilters={{customersFilterConfig.dateFilters}}
						@categoryFilters={{customersFilterConfig.categoryFilters}}
						@activeFilters={{this.filters.activeFilters}}
						@onAddFilter={{this.addFilter}}
						@onRemoveFilter={{this.removeFilter}}
						@onClearAll={{this.clearAllFilters}}
					>
						<div class="flex-1">
							<SearchBar
								@value={{this.searchQuery}}
								@onChange={{this.setSearchQuery}}
								@placeholder={{t
									"customers.list.search"
								}}
								@disabled={{this.isLoading}}
								@filters={{this.filters.activeFilters}}
								@onRemoveFilter={{this.removeFilter}}
								@onFilterClick={{this.filters.toggleFilterPopover}}
								@filterCount={{this.filters.filterCount}}
							/>
						</div>
					</FilterPopover>
					<ColumnSelector
						@columns={{customersColumnConfig.columns}}
						@visibleColumns={{this.columns.visibleColumns}}
						@columnOrder={{this.columns.columnOrder}}
						@onToggle={{this.columns.toggleColumn}}
						@onReset={{this.columns.resetColumns}}
						@onResetOrder={{this.columns.resetOrder}}
						@onReorderColumns={{this.columns.reorderColumns}}
						@hiddenCount={{this.columns.hiddenCount}}
						@verticalDividers={{this.columns.verticalDividers}}
						@onToggleVerticalDividers={{this.columns.toggleVerticalDividers}}
					/>
				</div>
			</div>

			<div class="flex-1 overflow-auto p-4">
				{{#if this.isLoading}}
					<div
						role="status"
						class="flex items-center justify-center py-8"
					>
						<div
							aria-hidden="true"
							class="h-8 w-8 animate-spin border-4 border-primary border-t-transparent"
						></div>
						<span class="sr-only">{{t
								"common.loading"
							}}</span>
					</div>
				{{else if this.error}}
					<div class="text-center py-8">
						<p
							class="text-destructive font-medium"
						>{{t
								"common.error"
								error=this.error
							}}</p>
						<p
							class="text-sm text-muted-foreground mt-2"
						>
							{{t
								"common.connection-hint"
							}}
						</p>
					</div>
				{{else if this.customers.length}}
					<table class="w-full">
						<thead>
							<tr
								class="border-b-2 border-primary"
							>
								{{#each
									this.headerCells
									key="id"
									as |cell|
								}}
									{{#if
										(eq
											cell.id
											"active_rentals"
										)
									}}
										<th
											class={{this.headerCellClass}}
											title={{t
												"customers.column.active-rentals"
											}}
										>
											<Package
												class="size-4"
											/>
										</th>
									{{else if
										(eq
											cell.id
											"total_rentals"
										)
									}}
										<th
											class={{this.headerCellClass}}
											title={{t
												"customers.list.total-rentals-title"
											}}
										>
											<History
												class="size-4"
											/>
										</th>
									{{else if
										(eq
											cell.id
											"newsletter"
										)
									}}
										<th
											class={{this.headerCellClass}}
											title={{t
												"customers.column.newsletter"
											}}
											aria-sort={{cell.ariaSort}}
										>
											<SortableHeader
												@ariaLabel={{t
													"customers.column.newsletter"
												}}
												@sortDirection={{cell.direction}}
												@onSort={{fn
													this.toggleSort
													cell.id
												}}
											>
												<Mail
													class="size-4"
												/>
											</SortableHeader>
										</th>
									{{else if
										cell.label
									}}
										<th
											class={{this.headerCellClass}}
											aria-sort={{cell.ariaSort}}
										>
											<SortableHeader
												@label={{cell.label}}
												@sortDirection={{cell.direction}}
												@onSort={{fn
													this.toggleSort
													cell.id
												}}
											/>
										</th>
									{{/if}}
								{{/each}}
							</tr>
						</thead>
						<tbody>
							{{#each
								this.customers
								key="id"
								as |customer|
							}}
								{{! template-lint-disable no-invalid-interactive }}
								<tr
									class={{rowClass
										customer
									}}
									{{on
										"click"
										(fn
											this.openCustomer
											customer
										)
									}}
								>
									{{#each
										this.columns.orderedVisibleColumns
										as |columnId|
									}}
										{{#if
											(eq
												columnId
												"iid"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 font-mono text-sm"
												}}
											>
												{{#if
													(eq
														this.openColumnId
														"iid"
													)
												}}
													<RowOpenButton
														@label={{openLabel
															customer
														}}
														@onOpen={{fn
															this.openCustomer
															customer
														}}
													>
														{{paddedIid
															customer
														}}
													</RowOpenButton>
												{{else}}
													{{paddedIid
														customer
													}}
												{{/if}}
											</td>
										{{else if
											(eq
												columnId
												"name"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3"
												}}
											>
												<div
													class="flex items-center gap-2"
												>
													<HighlightMarker
														@color={{customer.highlight_color}}
														@meanings={{CUSTOMER_HIGHLIGHT_MEANINGS}}
													/>
													{{#if
														(eq
															this.openColumnId
															"name"
														)
													}}
														<RowOpenButton
															@label={{openLabel
																customer
															}}
															@onOpen={{fn
																this.openCustomer
																customer
															}}
														>
															<span
															>{{customer.firstname}}
																{{customer.lastname}}</span>
														</RowOpenButton>
													{{else}}
														<span
														>{{customer.firstname}}
															{{customer.lastname}}</span>
													{{/if}}
												</div>
											</td>
										{{else if
											(eq
												columnId
												"email"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-muted-foreground"
												}}
											>
												{{if
													customer.email
													customer.email
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"phone"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-muted-foreground"
												}}
											>
												{{if
													customer.phone
													customer.phone
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"active_rentals"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-center"
												}}
											>
												{{if
													this.isLoadingStats
													"—"
													customer.active_rentals
												}}
											</td>
										{{else if
											(eq
												columnId
												"total_rentals"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-center"
												}}
											>
												{{if
													this.isLoadingStats
													"—"
													customer.total_rentals
												}}
											</td>
										{{else if
											(eq
												columnId
												"street"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{if
													customer.street
													customer.street
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"postal_code"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{if
													customer.postal_code
													customer.postal_code
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"city"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{if
													customer.city
													customer.city
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"registered_on"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-muted-foreground"
												}}
											>
												{{localDate
													customer.registered_on
												}}
											</td>
										{{else if
											(eq
												columnId
												"renewed_on"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-muted-foreground"
												}}
											>
												{{localDate
													customer.renewed_on
												}}
											</td>
										{{else if
											(eq
												columnId
												"newsletter"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{if
													customer.newsletter
													(t
														"common.yes"
													)
													(t
														"common.no"
													)
												}}
											</td>
										{{else if
											(eq
												columnId
												"remark"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{if
													customer.remark
													customer.remark
													"—"
												}}
											</td>
										{{/if}}
									{{/each}}
								</tr>
							{{/each}}
						</tbody>
					</table>

					<div
						class="h-4"
						{{this.observeEnd
							this.currentPage
							this.hasMore
							this.isLoadingMore
						}}
					></div>

					<div role="status">
						{{#if this.isLoadingMore}}
							<div
								class="flex items-center justify-center py-4"
							>
								<div
									aria-hidden="true"
									class="h-6 w-6 animate-spin border-4 border-primary border-t-transparent"
								></div>
								<span
									class="ml-2 text-sm text-muted-foreground"
								>
									{{t
										"common.loading-more"
									}}
								</span>
							</div>
						{{/if}}
					</div>

					{{#unless this.hasMore}}
						<div class="text-center py-4">
							<p
								class="text-sm text-muted-foreground"
							>
								{{t
									"customers.list.all-loaded"
								}}
							</p>
						</div>
					{{/unless}}
				{{else}}
					<EmptyState
						@entity="customers"
						@hasSearch={{if
							this.debouncedSearch
							true
							false
						}}
					/>
				{{/if}}
			</div>

			<CustomerDetailSheet
				@customer={{this.selectedCustomer}}
				@open={{this.isSheetOpen}}
				@onOpenChange={{this.setSheetOpen}}
				@onSave={{this.reloadFirstPage}}
			/>
		</div>
	</template>
}
