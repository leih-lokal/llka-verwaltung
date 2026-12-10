/**
 * Rentals page
 */

import Component from '@glimmer/component';
import { cached, tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import type { TOC } from '@ember/component/template-only';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import type RouterService from '@ember/routing/router-service';
import { service } from '@ember/service';
import { modifier } from 'ember-modifier';
import { eq, gt } from 'ember-truth-helpers';
import { RentalDetailSheet } from '@/components/detail-sheets/rental-detail-sheet';
import { FilterPopover } from '@/components/search/filter-popover';
import { SearchBar } from '@/components/search/search-bar';
import { ColumnSelector } from '@/components/table/column-selector';
import { EmptyState } from '@/components/table/empty-state';
import { RowOpenButton } from '@/components/table/row-open-button';
import { SortableHeader, ariaSort } from '@/components/table/sortable-header';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { FormattedId } from '@/components/ui/formatted-id';
import { rentalsFilterConfig } from '@/lib/filters/filter-configs';
import { ColumnVisibility, ListSort } from '@/lib/list/column-visibility';
import { buildRecordInListFilter } from '@/lib/filters/filter-utils';
import { ListFilters } from '@/lib/list/filters';
import { watchListQueryParams } from '@/lib/list/query-params';
import { buildRentalRow, type RentalRow } from '@/lib/rentals/list-rows';
import { collections } from '@/lib/pocketbase/client';
import { subscribeRealtime } from '@/lib/pocketbase/realtime-subscription';
import { buildRentalsListFilter } from '@/lib/rentals/list-filter';
import { rentalsColumnConfig } from '@/lib/tables/column-configs';
import { cn } from '@/lib/utils';
import { formatDate } from '@/lib/utils/formatting';
import { createRentalTemplate } from '@/lib/utils/rental-template';
import type ToastService from '@/services/toast';
import type { Rental, RentalExpanded } from '@/types';
import BadgeCheck from '~icons/lucide/badge-check';
import Check from '~icons/lucide/check';
import ChevronLeft from '~icons/lucide/chevron-left';
import ChevronRight from '~icons/lucide/chevron-right';
import Coins from '~icons/lucide/coins';
import Plus from '~icons/lucide/plus';
import Smile from '~icons/lucide/smile';
import Wallet from '~icons/lucide/wallet';
import { t } from 'ember-intl';
import { translate } from '@/lib/i18n';

/** Columns that can carry the row's open button, by preference */
const OPEN_BUTTON_COLUMNS = ['customer', 'rented_on'];

/** Columns with a text header (rentals.header.<column>) */
const TEXT_HEADER_COLUMNS = new Set([
	'customer',
	'items',
	'rented_on',
	'expected_on',
	'returned_on',
	'extended_on',
	'remark',
]);

function headerLabel(id: string) {
	return TEXT_HEADER_COLUMNS.has(id)
		? translate(`rentals.header.${id.replace(/_/g, '-')}`)
		: undefined;
}

const SEARCH_DEBOUNCE_MS = 500;
const PER_PAGE = 50;

function dateOrDash(value?: string) {
	return value ? formatDate(value) : '—';
}

function euroOrDash(amount: number) {
	return amount > 0 ? `${amount} €` : '—';
}

interface OpenableSignature {
	Args: { active: boolean; label: string; onOpen: () => void };
	Blocks: { default: [] };
}

const Openable: TOC<OpenableSignature> = <template>
	{{#if @active}}
		<RowOpenButton @label={{@label}} @onOpen={{@onOpen}}>
			{{yield}}
		</RowOpenButton>
	{{else}}
		{{yield}}
	{{/if}}
</template>;

export class RentalsPage extends Component {
	@service declare router: RouterService;
	@service declare toast: ToastService;

	@tracked rentals: RentalExpanded[] = [];
	@tracked isLoading = true;
	@tracked isLoadingMore = false;
	@tracked error: string | null = null;
	@tracked currentPage = 1;
	@tracked hasMore = true;
	@tracked searchQuery = '';
	@tracked debouncedSearch = '';
	@tracked selectedRental: RentalExpanded | null = null;
	@tracked isSheetOpen = false;
	@tracked sourceReservationId: string | undefined = undefined;

	filters = new ListFilters({
		entity: 'rentals',
		config: rentalsFilterConfig,
	});
	columns = new ColumnVisibility({
		entity: 'rentals',
		config: rentalsColumnConfig,
	});
	sort = new ListSort(rentalsColumnConfig);

	private searchTimer?: ReturnType<typeof setTimeout>;
	// bumped by every list request; responses of superseded requests are dropped
	private requestId = 0;

	constructor(owner: Owner, args: object) {
		super(owner, args);

		subscribeRealtime<Rental>(this, 'rental', {
			onCreated: async (rental) => {
				try {
					const expandedRental =
						await this.fetchIfListed(
							rental.id,
						);
					if (!expandedRental || this.isGone)
						return;
					if (
						this.rentals.some(
							(r) =>
								r.id ===
								rental.id,
						)
					)
						return;
					this.rentals = [
						expandedRental,
						...this.rentals,
					];
				} catch (err) {
					console.error(
						'Error fetching expanded rental:',
						err,
					);
				}
			},
			onUpdated: async (rental) => {
				try {
					const expandedRental =
						await this.fetchIfListed(
							rental.id,
						);
					if (this.isGone) return;
					this.rentals = expandedRental
						? this.rentals.map((r) =>
								r.id ===
								rental.id
									? expandedRental
									: r,
							)
						: this.rentals.filter(
								(r) =>
									r.id !==
									rental.id,
							);
				} catch (err) {
					console.error(
						'Error fetching expanded rental:',
						err,
					);
				}
			},
			onDeleted: (rental) => {
				this.rentals = this.rentals.filter(
					(r) => r.id !== rental.id,
				);
			},
			onResubscribe: () => this.reloadFirstPage(),
		});

		watchListQueryParams(this, this.router, 'rentals', {
			onNew: () => void this.newRentalFromQuery(),
			onOpen: (id) => void this.openRentalById(id),
		});
	}

	willDestroy() {
		super.willDestroy();
		clearTimeout(this.searchTimer);
	}

	get isGone() {
		return isDestroying(this) || isDestroyed(this);
	}

	get listFilter() {
		return buildRentalsListFilter(
			this.filters.activeFilters,
			this.debouncedSearch,
			rentalsFilterConfig,
		);
	}

	// null when the rental does not match the current search and filters
	async fetchIfListed(id: string) {
		const result = await collections
			.rentals()
			.getList<RentalExpanded>(1, 1, {
				filter: buildRecordInListFilter(
					id,
					this.listFilter,
				),
				expand: 'customer,items',
				skipTotal: true,
			});
		return result.items[0] ?? null;
	}

	fetchRentals = async (page: number) => {
		const requestId = ++this.requestId;
		const isStale = () =>
			requestId !== this.requestId || this.isGone;

		try {
			if (page === 1) this.isLoading = true;
			else this.isLoadingMore = true;

			const result = await collections
				.rentals()
				.getList<RentalExpanded>(page, PER_PAGE, {
					sort: this.sort.sortField,
					expand: 'customer,items',
					filter: this.listFilter,
					skipTotal: true,
				});
			if (isStale()) return;

			this.rentals =
				page === 1
					? result.items
					: [...this.rentals, ...result.items];
			this.hasMore = result.items.length === PER_PAGE;
			this.currentPage = page + 1;
			this.error = null;
		} catch (err) {
			if (isStale()) return;
			console.error('Error fetching rentals:', err);
			this.error =
				err instanceof Error
					? err.message
					: translate('rentals.list.load-error');
		} finally {
			if (!isStale()) {
				this.isLoading = false;
				this.isLoadingMore = false;
			}
		}
	};

	reloadFirstPage = () => {
		this.rentals = [];
		this.currentPage = 1;
		this.hasMore = true;
		return this.fetchRentals(1);
	};

	// runs on insert and whenever search, filters or sort change
	reloadOn = modifier((_element: Element, inputs: unknown[]) => {
		// reading the arguments makes the modifier depend on them
		void [...inputs];
		// deferred: the request must not make the modifier depend on what it reads
		void Promise.resolve().then(this.reloadFirstPage);
	});

	// re-created when the paging state changes, so a trigger that is still
	// in view after a page arrived loads the next one
	loadMoreWhenVisible = modifier(
		(
			element: Element,
			[page, hasMore, isLoading, isLoadingMore]: [
				number,
				boolean,
				boolean,
				boolean,
			],
		) => {
			const observer = new IntersectionObserver(
				(entries) => {
					if (
						entries[0]?.isIntersecting &&
						hasMore &&
						!isLoading &&
						!isLoadingMore
					) {
						void this.fetchRentals(page);
					}
				},
				{ threshold: 0.1 },
			);
			observer.observe(element);
			return () => observer.disconnect();
		},
	);

	@cached
	get rows(): RentalRow[] {
		return this.rentals.map(buildRentalRow);
	}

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

	get allLoaded() {
		return !this.hasMore && this.rentals.length > 0;
	}

	cellClass = (classes: string) => cn(classes, this.columns.dividerClass);

	setSearchQuery = (value: string) => {
		this.searchQuery = value;
		clearTimeout(this.searchTimer);
		this.searchTimer = setTimeout(() => {
			this.debouncedSearch = value;
		}, SEARCH_DEBOUNCE_MS);
	};

	openRental = (rental: RentalExpanded) => {
		this.selectedRental = rental;
		this.sourceReservationId = undefined;
		this.isSheetOpen = true;
	};

	newRental = () => {
		this.selectedRental = null;
		this.sourceReservationId = undefined;
		this.isSheetOpen = true;
	};

	async openRentalById(id: string) {
		try {
			const rental = await collections
				.rentals()
				.getOne<RentalExpanded>(id, {
					expand: 'customer,items',
				});
			if (!this.isGone) this.openRental(rental);
		} catch (err) {
			console.error('Failed to load rental:', err);
		}
	}

	// ?action=new, with optional pre-fill parameters of a reservation conversion
	async newRentalFromQuery() {
		const params = (this.router.currentRoute?.queryParams ??
			{}) as Record<string, string | undefined>;
		const customerIid = params['customer_iid'];
		const itemIds = params['item_ids'];
		if (!customerIid && !itemIds) {
			this.newRental();
			return;
		}

		const fromReservationId =
			params['from_reservation'] || undefined;
		const template = await createRentalTemplate({
			customerIid: customerIid
				? parseInt(customerIid, 10)
				: undefined,
			itemIids: itemIds
				?.split(',')
				.map((id) => parseInt(id, 10)),
			reservationId: fromReservationId,
			pickup: params['pickup'] || undefined,
		});
		if (this.isGone) return;

		if (template) {
			this.selectedRental = template;
			this.sourceReservationId = fromReservationId;
		} else {
			this.selectedRental = null;
			this.sourceReservationId = undefined;
			this.toast.warning(
				translate('rentals.list.prefill-error'),
			);
		}
		this.isSheetOpen = true;
	}

	// A closed sheet forgets the reservation being converted, so a later,
	// unrelated rental can't mark it done
	setSheetOpen = (open: boolean) => {
		this.isSheetOpen = open;
		if (!open) this.sourceReservationId = undefined;
	};

	handleRentalSave = () => {
		void this.reloadFirstPage();
		this.sourceReservationId = undefined;
	};

	<template>
		<div
			class="h-full flex flex-col"
			{{this.reloadOn
				this.debouncedSearch
				this.filters.activeFilters
				this.sort.sortField
			}}
		>
			<div
				class="border-b-2 border-primary bg-background p-4"
			>
				<div class="flex gap-2">
					<Button
						@size="sm"
						@class="h-10"
						{{on "click" this.newRental}}
					>
						<Plus class="size-4 mr-2" />
						{{t "common.new"}}
					</Button>
					<FilterPopover
						@open={{this.filters.isFilterPopoverOpen}}
						@onOpenChange={{this.filters.setIsFilterPopoverOpen}}
						@statusFilters={{rentalsFilterConfig.statusFilters}}
						@dateFilters={{rentalsFilterConfig.dateFilters}}
						@numericFilters={{rentalsFilterConfig.numericFilters}}
						@textFilters={{rentalsFilterConfig.textFilters}}
						@activeFilters={{this.filters.activeFilters}}
						@onAddFilter={{this.filters.addFilter}}
						@onRemoveFilter={{this.filters.removeFilter}}
						@onClearAll={{this.filters.clearAllFilters}}
					>
						<div class="flex-1">
							<SearchBar
								@value={{this.searchQuery}}
								@onChange={{this.setSearchQuery}}
								@placeholder={{t
									"rentals.list.search"
								}}
								@disabled={{this.isLoading}}
								@filters={{this.filters.activeFilters}}
								@onRemoveFilter={{this.filters.removeFilter}}
								@onFilterClick={{this.filters.toggleFilterPopover}}
								@filterCount={{this.filters.filterCount}}
							/>
						</div>
					</FilterPopover>
					<ColumnSelector
						@columns={{rentalsColumnConfig.columns}}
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
				{{else if this.rows.length}}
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
											"status"
										)
									}}
										<th
											class={{this.headerCellClass}}
											title={{t
												"rentals.header.status"
											}}
										>
											<BadgeCheck
												class="size-4"
											/>
										</th>
									{{else if
										(eq
											cell.id
											"deposit"
										)
									}}
										<th
											class={{this.headerCellClass}}
											aria-sort={{cell.ariaSort}}
										>
											<button
												type="button"
												disabled={{this.isLoading}}
												class="flex items-center gap-1 hover:text-primary transition-colors"
												title={{t
													"rentals.header.deposit"
												}}
												{{on
													"click"
													(fn
														this.sort.toggle
														cell.id
													)
												}}
											>
												<Coins
													class="size-4"
												/>
											</button>
										</th>
									{{else if
										(eq
											cell.id
											"deposit_back"
										)
									}}
										<th
											class={{this.headerCellClass}}
											aria-sort={{cell.ariaSort}}
										>
											<button
												type="button"
												disabled={{this.isLoading}}
												class="flex items-center gap-1 hover:text-primary transition-colors"
												title={{t
													"rentals.header.deposit-back"
												}}
												{{on
													"click"
													(fn
														this.sort.toggle
														cell.id
													)
												}}
											>
												<Wallet
													class="size-4"
												/>
											</button>
										</th>
									{{else if
										(eq
											cell.id
											"employee"
										)
									}}
										<th
											class={{this.headerCellClass}}
											aria-sort={{cell.ariaSort}}
										>
											<SortableHeader
												@ariaLabel={{t
													"rentals.header.employee"
												}}
												@sortDirection={{cell.direction}}
												@onSort={{fn
													this.sort.toggle
													cell.id
												}}
												@disabled={{this.isLoading}}
											>
												<div
													class="flex items-center gap-1"
												>
													<Smile
														class="size-4"
													/>
													<ChevronRight
														class="size-4"
													/>
												</div>
											</SortableHeader>
										</th>
									{{else if
										(eq
											cell.id
											"employee_back"
										)
									}}
										<th
											class={{this.headerCellClass}}
											aria-sort={{cell.ariaSort}}
										>
											<SortableHeader
												@ariaLabel={{t
													"rentals.header.employee-back"
												}}
												@sortDirection={{cell.direction}}
												@onSort={{fn
													this.sort.toggle
													cell.id
												}}
												@disabled={{this.isLoading}}
											>
												<div
													class="flex items-center gap-1"
												>
													<Smile
														class="size-4"
													/>
													<ChevronLeft
														class="size-4"
													/>
												</div>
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
													this.sort.toggle
													cell.id
												}}
												@disabled={{this.isLoading}}
											/>
										</th>
									{{/if}}
								{{/each}}
							</tr>
						</thead>
						<tbody>
							{{#each
								this.rows
								key="rental.id"
								as |row|
							}}
								{{! template-lint-disable no-invalid-interactive }}
								<tr
									class="border-b hover:bg-muted/50 transition-colors cursor-pointer"
									style={{row.style}}
									{{on
										"click"
										(fn
											this.openRental
											row.rental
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
												"customer"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3"
												}}
											>
												<Openable
													@active={{eq
														this.openColumnId
														"customer"
													}}
													@label={{row.openLabel}}
													@onOpen={{fn
														this.openRental
														row.rental
													}}
												>
													{{#if
														row.customer
													}}
														<span
															class="font-medium"
														>
															<span
																class="font-mono text-primary font-semibold mr-2"
															>
																{{~row.customerIid~}}
															</span>
															{{~row.customer.firstname}}
															{{row.customer.lastname}}
														</span>
													{{else}}
														<span
															class="text-muted-foreground"
														>—</span>
													{{/if}}
												</Openable>
											</td>
										{{else if
											(eq
												columnId
												"items"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{#if
													row.items.length
												}}
													<div
														class="space-y-1"
													>
														{{#each
															row.items
															key="item.id"
															as |entry|
														}}
															<span
																class="inline-block mr-2"
															>
																<FormattedId
																	@id={{entry.item.iid}}
																	@size="md"
																	@class="mr-2"
																/>
																{{~entry.item.name~}}
																{{#if
																	(gt
																		entry.copyCount
																		1
																	)
																~}}
																	<span
																		class="ml-1 text-xs text-neutral-600 font-medium"
																	>
																		{{~! ~}}(×{{entry.copyCount}}){{~! ~}}
																	</span>
																{{~/if~}}
																{{#if
																	entry.hasPartialReturn
																~}}
																	<span
																		class="ml-1 text-xs font-semibold text-green-800"
																	>
																		{{~t
																			"rentals.list.partly-returned"
																			returned=entry.returnedCount
																			total=entry.copyCount
																		~}}
																	</span>
																{{~/if~}}
																{{#if
																	entry.isReturned
																~}}
																	<Check
																		stroke-width="4"
																		class="inline-block ml-1 size-3.5 text-green-700"
																	/>
																	<span
																		class="sr-only"
																	>{{t
																			"rentals.list.returned"
																		}}</span>
																{{~/if~}}
															</span>
														{{/each}}
													</div>
												{{else}}
													{{t
														"rentals.list.item-count"
														count=row.rental.items.length
													}}
												{{/if}}
											</td>
										{{else if
											(eq
												columnId
												"rented_on"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-neutral-600"
												}}
											>
												<Openable
													@active={{eq
														this.openColumnId
														"rented_on"
													}}
													@label={{row.openLabel}}
													@onOpen={{fn
														this.openRental
														row.rental
													}}
												>
													{{formatDate
														row.rental.rented_on
													}}
												</Openable>
											</td>
										{{else if
											(eq
												columnId
												"expected_on"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-neutral-600"
												}}
											>
												{{formatDate
													row.rental.expected_on
												}}
											</td>
										{{else if
											(eq
												columnId
												"returned_on"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{dateOrDash
													row.rental.returned_on
												}}
											</td>
										{{else if
											(eq
												columnId
												"status"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3"
												}}
											>
												<Badge
													@variant="outline"
													@class={{if
														row.isActive
														"bg-red-600 text-white border-red-600"
													}}
												>
													{{row.statusLabel}}
												</Badge>
											</td>
										{{else if
											(eq
												columnId
												"extended_on"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-neutral-600"
												}}
											>
												{{dateOrDash
													row.rental.extended_on
												}}
											</td>
										{{else if
											(eq
												columnId
												"deposit"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{euroOrDash
													row.rental.deposit
												}}
											</td>
										{{else if
											(eq
												columnId
												"deposit_back"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{euroOrDash
													row.rental.deposit_back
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
													row.rental.remark
													row.rental.remark
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"employee"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{if
													row.rental.employee
													row.rental.employee
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"employee_back"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{if
													row.rental.employee_back
													row.rental.employee_back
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
						{{this.loadMoreWhenVisible
							this.currentPage
							this.hasMore
							this.isLoading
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

					{{#if this.allLoaded}}
						<div class="text-center py-4">
							<p
								class="text-sm text-muted-foreground"
							>
								{{t
									"rentals.list.all-loaded"
								}}
							</p>
						</div>
					{{/if}}
				{{else}}
					<EmptyState
						@entity="rentals"
						@hasSearch={{if
							this.debouncedSearch
							true
							false
						}}
					/>
				{{/if}}
			</div>

			<RentalDetailSheet
				@rental={{this.selectedRental}}
				@open={{this.isSheetOpen}}
				@onOpenChange={{this.setSheetOpen}}
				@onSave={{this.handleRentalSave}}
				@sourceReservationId={{this.sourceReservationId}}
			/>
		</div>
	</template>
}
