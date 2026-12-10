/**
 * Reservations page
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import type RouterService from '@ember/routing/router-service';
import { service } from '@ember/service';
import type { TOC } from '@ember/component/template-only';
import { modifier } from 'ember-modifier';
import { eq } from 'ember-truth-helpers';
import { RentalDetailSheet } from '@/components/detail-sheets/rental-detail-sheet';
import { ReservationDetailSheet } from '@/components/detail-sheets/reservation-detail-sheet';
import { FilterPopover } from '@/components/search/filter-popover';
import { SearchBar } from '@/components/search/search-bar';
import { ColumnSelector } from '@/components/table/column-selector';
import { EmptyState } from '@/components/table/empty-state';
import { RowOpenButton } from '@/components/table/row-open-button';
import { SortableHeader, ariaSort } from '@/components/table/sortable-header';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { FormattedId } from '@/components/ui/formatted-id';
import { reservationsFilterConfig } from '@/lib/filters/filter-configs';
import { buildRecordInListFilter } from '@/lib/filters/filter-utils';
import { ColumnVisibility, ListSort } from '@/lib/list/column-visibility';
import { ListFilters, type FilterSpec } from '@/lib/list/filters';
import { watchListQueryParams } from '@/lib/list/query-params';
import { collections } from '@/lib/pocketbase/client';
import { subscribeRealtime } from '@/lib/pocketbase/realtime-subscription';
import { buildListFilter } from '@/lib/reservations/list-filter';
import { reservationsColumnConfig } from '@/lib/tables/column-configs';
import { cn } from '@/lib/utils';
import { formatDateTime } from '@/lib/utils/formatting';
import { buildRentalTemplate } from '@/lib/utils/rental-template';
import type {
	Customer,
	RentalExpanded,
	Reservation,
	ReservationExpanded,
} from '@/types';
import ArrowsUpFromLine from '~icons/lucide/arrows-up-from-line';
import Check from '~icons/lucide/check';
import CheckCircle2Icon from '~icons/lucide/circle-check';
import PlusIcon from '~icons/lucide/plus';
import UserPlus from '~icons/lucide/user-plus';
import X from '~icons/lucide/x';
import { t } from 'ember-intl';
import { translate } from '@/lib/i18n';

/** Columns that can carry the row's open button, by preference */
const OPEN_BUTTON_COLUMNS = ['customer_name', 'otp', 'pickup'];

/** Columns with a text header (reservations.header.<column>) */
const TEXT_HEADER_COLUMNS = new Set([
	'customer_name',
	'items',
	'customer_phone',
	'pickup',
	'customer_email',
	'customer_iid',
	'comments',
	'on_premises',
]);

function headerLabel(id: string) {
	return TEXT_HEADER_COLUMNS.has(id)
		? translate(`reservations.header.${id.replace(/_/g, '-')}`)
		: undefined;
}

const SEARCH_DEBOUNCE_MS = 500;
const PER_PAGE = 50;

function paddedCustomerIid(reservation: ReservationExpanded) {
	return String(reservation.customer_iid).padStart(4, '0');
}

function hasName(reservation: ReservationExpanded) {
	return !!reservation.customer_name?.trim();
}

function openLabel(reservation: ReservationExpanded) {
	const name = reservation.customer_name?.trim();
	const who = !name
		? reservation.customer_email ||
			translate('reservations.list.no-email')
		: reservation.customer_iid
			? `#${paddedCustomerIid(reservation)} ${name}`
			: name;
	return translate('reservations.list.open-row', {
		who,
		pickup: formatDateTime(reservation.pickup),
	});
}

function otpText(reservation: ReservationExpanded) {
	return reservation.otp
		? `${reservation.otp.slice(0, 3)} ${reservation.otp.slice(3)}`
		: '—';
}

function stopPropagation(event: Event) {
	event.stopPropagation();
}

const Openable: TOC<{
	Args: { active: boolean; label: string; onOpen: () => void };
	Blocks: { default: [] };
}> = <template>
	{{#if @active}}
		<RowOpenButton @label={{@label}} @onOpen={{@onOpen}}>
			{{yield}}
		</RowOpenButton>
	{{else}}
		{{yield}}
	{{/if}}
</template>;

export class ReservationsPage extends Component {
	@service declare router: RouterService;

	@tracked reservations: ReservationExpanded[] = [];
	@tracked isLoading = true;
	@tracked isLoadingMore = false;
	@tracked error: string | null = null;
	@tracked currentPage = 1;
	@tracked hasMore = true;
	@tracked searchQuery = '';
	@tracked debouncedSearch = '';
	@tracked selectedReservation: ReservationExpanded | null = null;
	@tracked isSheetOpen = false;

	@tracked isRentalSheetOpen = false;
	@tracked rentalFromReservation: RentalExpanded | null = null;
	// Separate from selectedReservation: the row's convert button does not set it
	@tracked convertSourceReservationId: string | undefined = undefined;

	filters = new ListFilters({
		entity: 'reservations',
		config: reservationsFilterConfig,
	});
	columns = new ColumnVisibility({
		entity: 'reservations',
		config: reservationsColumnConfig,
	});
	sort = new ListSort(reservationsColumnConfig);

	// Bumped by every list request so responses of superseded ones are dropped
	private requestId = 0;
	private searchTimer?: ReturnType<typeof setTimeout>;

	constructor(owner: Owner, args: object) {
		super(owner, args);

		watchListQueryParams(this, this.router, 'reservations', {
			onNew: this.newReservation,
			onOpen: (id) => void this.openReservationById(id),
		});

		subscribeRealtime<Reservation>(this, 'reservation', {
			onCreated: async (reservation) => {
				try {
					const expanded =
						await this.fetchIfListed(
							reservation.id,
						);
					if (!expanded || this.isGone) return;
					if (
						this.reservations.some(
							(r) =>
								r.id ===
								reservation.id,
						)
					)
						return;
					this.reservations = [
						expanded,
						...this.reservations,
					];
				} catch (err) {
					console.error(
						'Error fetching expanded reservation:',
						err,
					);
				}
			},
			onUpdated: async (reservation) => {
				try {
					const expanded =
						await this.fetchIfListed(
							reservation.id,
						);
					if (this.isGone) return;
					// Drop it if it no longer matches the filters
					this.reservations = expanded
						? this.reservations.map((r) =>
								r.id ===
								reservation.id
									? expanded
									: r,
							)
						: this.reservations.filter(
								(r) =>
									r.id !==
									reservation.id,
							);
				} catch (err) {
					console.error(
						'Error fetching expanded reservation:',
						err,
					);
				}
			},
			onDeleted: (reservation) => {
				this.reservations = this.reservations.filter(
					(r) => r.id !== reservation.id,
				);
			},
			// Changes missed while paused or disconnected
			onResubscribe: () => this.reloadFirstPage(),
		});

		this.reloadFirstPage();
	}

	willDestroy() {
		super.willDestroy();
		clearTimeout(this.searchTimer);
	}

	get isGone() {
		return isDestroying(this) || isDestroyed(this);
	}

	buildFilter() {
		return buildListFilter(
			this.filters.activeFilters,
			this.debouncedSearch,
			reservationsFilterConfig,
		);
	}

	// The reservation (expanded) if it matches the current search and filters
	async fetchIfListed(id: string) {
		const result = await collections
			.reservations()
			.getList<ReservationExpanded>(1, 1, {
				filter: buildRecordInListFilter(
					id,
					this.buildFilter(),
				),
				expand: 'items',
				skipTotal: true,
			});
		return result.items[0] ?? null;
	}

	async openReservationById(id: string) {
		try {
			const reservation = await collections
				.reservations()
				.getOne<ReservationExpanded>(id, {
					expand: 'customer,items',
				});
			if (this.isGone) return;
			this.openReservation(reservation);
		} catch (err) {
			console.error('Failed to load reservation:', err);
		}
	}

	fetchReservations = async (page: number) => {
		const requestId = ++this.requestId;
		const isStale = () =>
			requestId !== this.requestId || this.isGone;

		try {
			const isInitialLoad = page === 1;
			if (isInitialLoad) {
				this.isLoading = true;
			} else {
				this.isLoadingMore = true;
			}

			const result = await collections
				.reservations()
				.getList<ReservationExpanded>(page, PER_PAGE, {
					sort: this.sort.sortField,
					expand: 'items',
					filter: this.buildFilter(),
					skipTotal: true,
				});
			if (isStale()) return;

			this.reservations = isInitialLoad
				? result.items
				: [...this.reservations, ...result.items];
			this.hasMore = result.items.length === PER_PAGE;
			this.currentPage = page + 1;
			this.error = null;
		} catch (err) {
			if (isStale()) return;
			console.error('Error fetching reservations:', err);
			this.error =
				err instanceof Error
					? err.message
					: translate(
							'reservations.list.load-error',
						);
		} finally {
			if (!isStale()) {
				this.isLoading = false;
				this.isLoadingMore = false;
			}
		}
	};

	// Start over at page 1. Also how the realtime subscription catches up.
	reloadFirstPage = () => {
		this.reservations = [];
		this.currentPage = 1;
		this.hasMore = true;
		void this.fetchReservations(1);
	};

	// The arguments are only read so that the observer is rebuilt after each
	// page: a sentinel still in view then reports again and loads the next one.
	observeEnd = modifier((element: HTMLElement, state: unknown[]) => {
		void state;
		const observer = new IntersectionObserver(
			(entries) => {
				if (
					entries[0]?.isIntersecting &&
					this.hasMore &&
					!this.isLoading &&
					!this.isLoadingMore
				) {
					void this.fetchReservations(
						this.currentPage,
					);
				}
			},
			{ threshold: 0.1 },
		);
		observer.observe(element);
		return () => observer.disconnect();
	});

	addFilter = (filter: FilterSpec) => {
		this.filters.addFilter(filter);
		this.reloadFirstPage();
	};

	removeFilter = (filterId: string) => {
		this.filters.removeFilter(filterId);
		this.reloadFirstPage();
	};

	clearAllFilters = () => {
		this.filters.clearAllFilters();
		this.reloadFirstPage();
	};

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

	openReservation = (reservation: ReservationExpanded) => {
		this.selectedReservation = reservation;
		this.isSheetOpen = true;
	};

	newReservation = () => {
		this.selectedReservation = null;
		this.isSheetOpen = true;
	};

	setSheetOpen = (open: boolean) => {
		this.isSheetOpen = open;
	};

	handleReservationSave = () => {
		this.reloadFirstPage();
	};

	convertToRental = async (reservation: ReservationExpanded) => {
		this.isSheetOpen = false;

		let customer: Customer | undefined;
		if (reservation.customer_iid) {
			try {
				customer = await collections
					.customers()
					.getFirstListItem<Customer>(
						`iid=${reservation.customer_iid}`,
					);
			} catch (err) {
				console.error('Error fetching customer:', err);
			}
			if (this.isGone) return;
		}

		// The loan period starts at the pickup day if that is still in the future
		this.rentalFromReservation = buildRentalTemplate({
			customer,
			items: reservation.expand?.items || [],
			pickup: reservation.pickup,
			remark: reservation.comments,
		});
		this.convertSourceReservationId = reservation.id;
		this.isRentalSheetOpen = true;
	};

	// A later, unrelated rental must not mark the reservation done
	setRentalSheetOpen = (open: boolean) => {
		this.isRentalSheetOpen = open;
		if (!open) this.convertSourceReservationId = undefined;
	};

	handleRentalSave = () => {
		this.isRentalSheetOpen = false;
		this.rentalFromReservation = null;
		this.convertSourceReservationId = undefined;
		this.reloadFirstPage();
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
						{{on
							"click"
							this.newReservation
						}}
					>
						<PlusIcon class="size-4 mr-2" />
						{{t "common.new"}}
					</Button>
					<FilterPopover
						@open={{this.filters.isFilterPopoverOpen}}
						@onOpenChange={{this.filters.setIsFilterPopoverOpen}}
						@statusFilters={{reservationsFilterConfig.statusFilters}}
						@dateFilters={{reservationsFilterConfig.dateFilters}}
						@categoryFilters={{reservationsFilterConfig.categoryFilters}}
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
									"reservations.list.search"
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
						@columns={{reservationsColumnConfig.columns}}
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
				{{else if this.reservations.length}}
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
											aria-sort={{cell.ariaSort}}
										>
											<button
												type="button"
												class="flex items-center gap-1 hover:text-primary transition-colors"
												title={{t
													"reservations.header.status"
												}}
												{{on
													"click"
													(fn
														this.toggleSort
														cell.id
													)
												}}
											>
												<CheckCircle2Icon
													class="size-4"
												/>
											</button>
										</th>
									{{else if
										(eq
											cell.id
											"is_new_customer"
										)
									}}
										<th
											class={{this.headerCellClass}}
											aria-sort={{cell.ariaSort}}
										>
											<SortableHeader
												@ariaLabel="Neunutzer"
												@sortDirection={{cell.direction}}
												@onSort={{fn
													this.toggleSort
													cell.id
												}}
											>
												<UserPlus
													class="size-4"
												/>
											</SortableHeader>
										</th>
									{{else if
										(eq
											cell.id
											"otp"
										)
									}}
										<th
											class={{this.headerCellClass}}
										>
											<span
												class="text-sm font-medium"
											>OTP</span>
										</th>
									{{else if
										(eq
											cell.id
											"actions"
										)
									}}
										<th
											class={{this.cellClass
												"px-4 py-2 text-center"
											}}
										>
											<span
												class="text-sm font-medium"
											>{{t
													"reservations.column.actions"
												}}</span>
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
								this.reservations
								key="id"
								as |reservation|
							}}
								{{! template-lint-disable no-invalid-interactive }}
								<tr
									class="border-b hover:bg-muted/50 transition-colors cursor-pointer"
									{{on
										"click"
										(fn
											this.openReservation
											reservation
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
												"customer_name"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3"
												}}
											>
												<Openable
													@active={{eq
														columnId
														this.openColumnId
													}}
													@label={{openLabel
														reservation
													}}
													@onOpen={{fn
														this.openReservation
														reservation
													}}
												>
													{{#if
														(hasName
															reservation
														)
													}}
														{{#if
															reservation.customer_iid
														}}
															<span
																class="font-medium"
															>
																<span
																	class="font-mono text-primary mr-2"
																>#{{paddedCustomerIid
																		reservation
																	}}</span>
																{{reservation.customer_name}}
															</span>
														{{else}}
															<span
																class="font-medium"
															>{{reservation.customer_name}}</span>
														{{/if}}
													{{else}}
														<span
															class="flex items-center gap-2"
														>
															<Badge
																@variant="default"
																@class="text-xs shrink-0"
															>
																★
															</Badge>
															<span
																class="font-mono text-primary text-sm truncate"
															>
																{{if
																	reservation.customer_email
																	reservation.customer_email
																	(t
																		"reservations.list.no-email"
																	)
																}}
															</span>
														</span>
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
													reservation.expand.items.length
												}}
													{{#each
														reservation.expand.items
														key="id"
														as |reserved|
													}}
														<span
															class="inline-block mr-2"
														>
															<FormattedId
																@id={{reserved.iid}}
																@size="md"
																@class="mr-2"
															/>
															{{reserved.name}}
														</span>
													{{/each}}
												{{else}}
													{{t
														"reservations.list.item-count"
														count=reservation.items.length
													}}
												{{/if}}
											</td>
										{{else if
											(eq
												columnId
												"customer_phone"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-muted-foreground"
												}}
											>
												{{if
													reservation.customer_phone
													reservation.customer_phone
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"pickup"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-muted-foreground"
												}}
											>
												<Openable
													@active={{eq
														columnId
														this.openColumnId
													}}
													@label={{openLabel
														reservation
													}}
													@onOpen={{fn
														this.openReservation
														reservation
													}}
												>
													{{formatDateTime
														reservation.pickup
													}}
												</Openable>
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
													@variant={{if
														reservation.done
														"default"
														"outline"
													}}
												>
													{{if
														reservation.done
														(t
															"reservations.filter.done-true"
														)
														(t
															"reservations.filter.done-false"
														)
													}}
												</Badge>
											</td>
										{{else if
											(eq
												columnId
												"customer_email"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-muted-foreground"
												}}
											>
												{{if
													reservation.customer_email
													reservation.customer_email
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"customer_iid"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm font-mono"
												}}
											>
												{{#if
													reservation.customer_iid
												}}
													{{paddedCustomerIid
														reservation
													}}
												{{else}}
													—
												{{/if}}
											</td>
										{{else if
											(eq
												columnId
												"is_new_customer"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{#if
													reservation.is_new_customer
												}}
													<Check
														class="size-4 text-green-600"
													/>
												{{else}}
													<X
														class="size-4 text-muted-foreground"
													/>
												{{/if}}
												<span
													class="sr-only"
												>{{if
														reservation.is_new_customer
														(t
															"common.yes"
														)
														(t
															"common.no"
														)
													}}</span>
											</td>
										{{else if
											(eq
												columnId
												"comments"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{if
													reservation.comments
													reservation.comments
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"on_premises"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{#if
													reservation.on_premises
												}}
													<Check
														class="size-4 text-green-600"
													/>
												{{else}}
													<X
														class="size-4 text-muted-foreground"
													/>
												{{/if}}
												<span
													class="sr-only"
												>{{if
														reservation.on_premises
														(t
															"common.yes"
														)
														(t
															"common.no"
														)
													}}</span>
											</td>
										{{else if
											(eq
												columnId
												"otp"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-base font-mono font-semibold text-primary"
												}}
											>
												<Openable
													@active={{eq
														columnId
														this.openColumnId
													}}
													@label={{openLabel
														reservation
													}}
													@onOpen={{fn
														this.openReservation
														reservation
													}}
												>
													{{otpText
														reservation
													}}
												</Openable>
											</td>
										{{else if
											(eq
												columnId
												"actions"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3"
												}}
												{{on
													"click"
													stopPropagation
												}}
											>
												<div
													class="flex justify-center"
												>
													<Button
														@size="sm"
														@variant="default"
														@class="h-8"
														title={{t
															"reservations.list.convert"
														}}
														{{on
															"click"
															(fn
																this.convertToRental
																reservation
															)
														}}
													>
														<ArrowsUpFromLine
															class="h-4 w-4"
														/>
													</Button>
												</div>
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
									"reservations.list.all-loaded"
								}}
							</p>
						</div>
					{{/unless}}
				{{else}}
					<EmptyState
						@entity="reservations"
						@hasSearch={{if
							this.debouncedSearch
							true
							false
						}}
					/>
				{{/if}}
			</div>

			<ReservationDetailSheet
				@reservation={{this.selectedReservation}}
				@open={{this.isSheetOpen}}
				@onOpenChange={{this.setSheetOpen}}
				@onSave={{this.handleReservationSave}}
				@onConvertToRental={{this.convertToRental}}
			/>

			<RentalDetailSheet
				@rental={{this.rentalFromReservation}}
				@open={{this.isRentalSheetOpen}}
				@onOpenChange={{this.setRentalSheetOpen}}
				@onSave={{this.handleRentalSave}}
				@sourceReservationId={{this.convertSourceReservationId}}
			/>
		</div>
	</template>
}
