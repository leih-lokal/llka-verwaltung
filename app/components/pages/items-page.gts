/**
 * Items page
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
import { ItemDetailSheet } from '@/components/detail-sheets/item-detail-sheet';
import { FilterPopover } from '@/components/search/filter-popover';
import { SearchBar } from '@/components/search/search-bar';
import { ColumnSelector } from '@/components/table/column-selector';
import { EmptyState } from '@/components/table/empty-state';
import { HighlightMarker } from '@/components/table/highlight-marker';
import { RowOpenButton } from '@/components/table/row-open-button';
import { SortableHeader, ariaSort } from '@/components/table/sortable-header';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { FormattedId } from '@/components/ui/formatted-id';
import {
	HoverCard,
	HoverCardContent,
	HoverCardTrigger,
} from '@/components/ui/hover-card';
import { getCategoryLabel } from '@/lib/constants/categories';
import { ITEM_HIGHLIGHT_MEANINGS } from '@/lib/constants/colors';
import {
	getItemStatusLabel,
	ITEM_STATUS_COLORS,
} from '@/lib/constants/statuses';
import { itemsFilterConfig } from '@/lib/filters/filter-configs';
import { buildRecordInListFilter } from '@/lib/filters/filter-utils';
import { buildListFilter } from '@/lib/items/list-filter';
import { ColumnVisibility, ListSort } from '@/lib/list/column-visibility';
import { ListFilters, type FilterSpec } from '@/lib/list/filters';
import { watchListQueryParams } from '@/lib/list/query-params';
import { collections, pb } from '@/lib/pocketbase/client';
import { subscribeRealtime } from '@/lib/pocketbase/realtime-subscription';
import { itemsColumnConfig } from '@/lib/tables/column-configs';
import { cn } from '@/lib/utils';
import { enrichItemsWithStats } from '@/lib/utils/item-stats';
import { ItemStatus, type Item, type ItemWithStats } from '@/types';
import Coins from '~icons/lucide/coins';
import Copy from '~icons/lucide/copy';
import History from '~icons/lucide/history';
import ImageIcon from '~icons/lucide/image';
import Plus from '~icons/lucide/plus';
import Wrench from '~icons/lucide/wrench';
import { t } from 'ember-intl';
import { currentLocale, translate } from '@/lib/i18n';

/** Columns that can carry the row's open button, by preference */
const OPEN_BUTTON_COLUMNS = ['iid', 'name'];

/** Columns with a text header (the column label) */
const TEXT_HEADER_COLUMNS = new Set([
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
]);

/** Columns with an icon header, and the key of its tooltip */
const ICON_HEADER_TITLE_KEYS: Record<string, string> = {
	deposit: 'items.list.deposit-title',
	parts: 'items.column.parts',
	copies: 'items.column.copies',
};

function headerLabel(id: string) {
	return TEXT_HEADER_COLUMNS.has(id)
		? translate(`items.column.${id.replace(/_/g, '-')}`)
		: undefined;
}

function iconTitle(id: string) {
	const key = ICON_HEADER_TITLE_KEYS[id];
	return key ? translate(key) : undefined;
}

const SEARCH_DEBOUNCE_MS = 500;
const PER_PAGE = 50;

function openLabel(item: Item) {
	return translate('items.list.open-row', {
		iid: String(item.iid).padStart(4, '0'),
		name: item.name,
	});
}

function rowClass(item: Item) {
	return `border-b hover:bg-muted/50 transition-colors cursor-pointer ${
		item.status !== ItemStatus.InStock
			? 'text-muted-foreground bg-muted'
			: ''
	}`;
}

function categories(item: Item) {
	return item.category.length > 0
		? item.category.map(getCategoryLabel).join(', ')
		: '—';
}

function euros(amount?: number) {
	return amount && amount > 0 ? `${amount} €` : '—';
}

function moreImagesText(item: Item) {
	const more = (item.images?.length ?? 0) - 1;
	return `+${more} weitere${more === 1 ? 's' : ''} Bild${more === 1 ? '' : 'er'}`;
}

function hasSeveralImages(item: Item) {
	return (item.images?.length ?? 0) > 1;
}

function firstImage(item: Item) {
	return item.images?.[0];
}

function imageUrl(item: Item, thumb: string) {
	return pb.files.getURL(item, item.images?.[0] ?? '', { thumb });
}

function statusVariant(item: Item) {
	return ITEM_STATUS_COLORS[item.status];
}

function statusLabel(item: Item) {
	return getItemStatusLabel(item.status);
}

function localDate(value: string) {
	return new Date(value).toLocaleDateString(currentLocale());
}

function stopPropagation(event: Event) {
	event.stopPropagation();
}

export class ItemsPage extends Component {
	@service declare router: RouterService;

	@tracked items: ItemWithStats[] = [];
	@tracked isLoading = true;
	@tracked isLoadingMore = false;
	@tracked error: string | null = null;
	@tracked currentPage = 1;
	@tracked hasMore = true;
	@tracked searchQuery = '';
	@tracked debouncedSearch = '';
	@tracked selectedItem: Item | null = null;
	@tracked isSheetOpen = false;

	filters = new ListFilters({
		entity: 'items',
		config: itemsFilterConfig,
		defaultFilters: [
			{
				type: 'status',
				field: 'status',
				operator: '!=',
				value: 'deleted',
				exclude: true,
			},
		],
	});
	columns = new ColumnVisibility({
		entity: 'items',
		config: itemsColumnConfig,
	});
	sort = new ListSort(itemsColumnConfig);

	private searchTimer?: ReturnType<typeof setTimeout>;
	// Bumped by every list request so responses of superseded ones are dropped
	private requestId = 0;

	constructor(owner: Owner, args: object) {
		super(owner, args);

		watchListQueryParams(this, this.router, 'items', {
			onNew: this.newItem,
			onOpen: (id) => {
				collections
					.items()
					.getOne<Item>(id)
					.then((item) => {
						if (!this.isGone)
							this.openItem(item);
					})
					.catch((err) =>
						console.error(
							'Failed to load item:',
							err,
						),
					);
			},
		});

		subscribeRealtime<Item>(this, 'item', {
			onCreated: async (item) => {
				try {
					if (!(await this.isListed(item.id)))
						return;
					const enriched =
						await enrichItemsWithStats([
							item,
						]);
					if (
						this.isGone ||
						this.items.some(
							(i) => i.id === item.id,
						)
					)
						return;
					this.items = [
						enriched[0],
						...this.items,
					];
				} catch (err) {
					console.error(
						'Error handling created item:',
						err,
					);
				}
			},
			onUpdated: async (item) => {
				try {
					if (!(await this.isListed(item.id))) {
						if (this.isGone) return;
						this.items = this.items.filter(
							(i) => i.id !== item.id,
						);
						return;
					}
					const enriched =
						await enrichItemsWithStats([
							item,
						]);
					if (this.isGone) return;
					this.items = this.items.map((i) =>
						i.id === item.id
							? enriched[0]
							: i,
					);
				} catch (err) {
					console.error(
						'Error handling updated item:',
						err,
					);
				}
			},
			onDeleted: (item) => {
				this.items = this.items.filter(
					(i) => i.id !== item.id,
				);
			},
			onResubscribe: () => this.reloadFirstPage(),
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
			itemsFilterConfig,
		);
	}

	// Whether an item matches the current search and filters
	private async isListed(id: string) {
		const result = await collections.items().getList<Item>(1, 1, {
			filter: buildRecordInListFilter(id, this.listFilter),
			fields: 'id',
			skipTotal: true,
		});
		return result.items.length > 0;
	}

	fetchItems = async (page: number) => {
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
				.items()
				.getList<Item>(page, PER_PAGE, {
					sort: this.sort.sortField,
					filter: this.listFilter,
					skipTotal: true,
				});
			if (isStale()) return;

			const enrichedItems = await enrichItemsWithStats(
				result.items,
			);
			if (isStale()) return;

			this.items = isInitialLoad
				? enrichedItems
				: [...this.items, ...enrichedItems];
			this.hasMore = result.items.length === PER_PAGE;
			this.currentPage = page + 1;
			this.error = null;
		} catch (err) {
			if (isStale()) return;
			console.error('Error fetching items:', err);
			this.error =
				err instanceof Error
					? err.message
					: translate('items.list.load-error');
		} finally {
			if (!isStale()) {
				this.isLoading = false;
				this.isLoadingMore = false;
			}
		}
	};

	// Start over at page 1. Also how the realtime subscription catches up.
	reloadFirstPage = () => {
		this.items = [];
		this.currentPage = 1;
		this.hasMore = true;
		void this.fetchItems(1);
	};

	// The arguments rebuild the observer after each page, as the React effect
	// does, so a trigger that is still visible loads the next page.
	observeScrollEnd = modifier<{
		Element: HTMLElement;
		Args: { Positional: [number, boolean, boolean] };
	}>((element) => {
		const observer = new IntersectionObserver(
			(entries) => {
				if (
					entries[0]?.isIntersecting &&
					this.hasMore &&
					!this.isLoading &&
					!this.isLoadingMore
				) {
					void this.fetchItems(this.currentPage);
				}
			},
			{ threshold: 0.1 },
		);
		observer.observe(element);
		return () => observer.disconnect();
	});

	addFilter = (filter: FilterSpec) => {
		this.reloadIfFiltersChange(() =>
			this.filters.addFilter(filter),
		);
	};

	removeFilter = (filterId: string) => {
		this.reloadIfFiltersChange(() =>
			this.filters.removeFilter(filterId),
		);
	};

	clearAllFilters = () => {
		this.reloadIfFiltersChange(this.filters.clearAllFilters);
	};

	private reloadIfFiltersChange(change: () => void) {
		const before = this.filters.activeFilters;
		change();
		if (this.filters.activeFilters !== before)
			this.reloadFirstPage();
	}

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
				iconTitle: iconTitle(id),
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

	openItem = (item: Item) => {
		this.selectedItem = item;
		this.isSheetOpen = true;
	};

	newItem = () => {
		this.selectedItem = null;
		this.isSheetOpen = true;
	};

	setSheetOpen = (open: boolean) => {
		this.isSheetOpen = open;
	};

	handleItemSave = () => {
		this.items = [];
		this.currentPage = 1;
		void this.fetchItems(1);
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
						{{on "click" this.newItem}}
					>
						<Plus class="size-4 mr-2" />
						{{t "common.new"}}
					</Button>
					<FilterPopover
						@open={{this.filters.isFilterPopoverOpen}}
						@onOpenChange={{this.filters.setIsFilterPopoverOpen}}
						@statusFilters={{itemsFilterConfig.statusFilters}}
						@dateFilters={{itemsFilterConfig.dateFilters}}
						@categoryFilters={{itemsFilterConfig.categoryFilters}}
						@numericFilters={{itemsFilterConfig.numericFilters}}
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
									"items.list.search"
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
						@columns={{itemsColumnConfig.columns}}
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
				{{else if this.items.length}}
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
											"images"
										)
									}}
										<th
											class={{this.headerCellClass}}
										>
											<span
												class="text-sm font-medium"
											>{{t
													"items.column.images"
												}}</span>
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
												"items.list.total-rentals-title"
											}}
										>
											<History
												class="size-4"
											/>
										</th>
									{{else if
										cell.iconTitle
									}}
										<th
											class={{this.headerCellClass}}
											aria-sort={{cell.ariaSort}}
										>
											<button
												type="button"
												class="flex items-center gap-1 hover:text-primary transition-colors"
												title={{cell.iconTitle}}
												disabled={{this.isLoading}}
												{{on
													"click"
													(fn
														this.toggleSort
														cell.id
													)
												}}
											>
												{{#if
													(eq
														cell.id
														"deposit"
													)
												}}<Coins
														class="size-4"
													/>{{else if
													(eq
														cell.id
														"parts"
													)
												}}<Wrench
														class="size-4"
													/>{{else}}<Copy
														class="size-4"
													/>{{/if}}
											</button>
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
												@disabled={{this.isLoading}}
											/>
										</th>
									{{/if}}
								{{/each}}
							</tr>
						</thead>
						<tbody>
							{{#each
								this.items
								key="id"
								as |item|
							}}
								{{! template-lint-disable no-invalid-interactive }}
								<tr
									class={{rowClass
										item
									}}
									{{on
										"click"
										(fn
											this.openItem
											item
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
													"px-4 py-3"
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
															item
														}}
														@onOpen={{fn
															this.openItem
															item
														}}
													>
														<FormattedId
															@id={{item.iid}}
															@size="lg"
														/>
													</RowOpenButton>
												{{else}}
													<FormattedId
														@id={{item.iid}}
														@size="lg"
													/>
												{{/if}}
											</td>
										{{else if
											(eq
												columnId
												"images"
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
												{{#if
													(firstImage
														item
													)
												}}
													<HoverCard
														@openDelay={{200}}
													>
														<HoverCardTrigger
															@asChild={{true}}
															as |trigger|
														>
															<div
																class="w-10 h-10 rounded overflow-hidden border border-border cursor-pointer"
																{{trigger.modifiers}}
															>
																<img
																	src={{imageUrl
																		item
																		"40x40f"
																	}}
																	alt={{item.name}}
																	class="w-full h-full object-cover"
																	loading="lazy"
																	decoding="async"
																	width="40"
																	height="40"
																/>
															</div>
														</HoverCardTrigger>
														<HoverCardContent
															@class="w-80 p-2"
														>
															<img
																src={{imageUrl
																	item
																	"512x512f"
																}}
																alt={{item.name}}
																class="w-full h-auto rounded"
																loading="lazy"
																decoding="async"
																width="300"
																height="300"
															/>
															{{#if
																(hasSeveralImages
																	item
																)
															}}
																<p
																	class="text-xs text-muted-foreground mt-2 text-center"
																>
																	{{moreImagesText
																		item
																	}}
																</p>
															{{/if}}
														</HoverCardContent>
													</HoverCard>
												{{else}}
													<div
														class="w-10 h-10 rounded border border-dashed border-border flex items-center justify-center bg-muted/20"
													>
														<ImageIcon
															class="size-4 text-muted-foreground"
														/>
													</div>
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
													"px-4 py-3 font-medium"
												}}
											>
												<div
													class="flex items-center gap-2"
												>
													<HighlightMarker
														@color={{item.highlight_color}}
														@meanings={{ITEM_HIGHLIGHT_MEANINGS}}
													/>
													{{#if
														(eq
															this.openColumnId
															"name"
														)
													}}
														<RowOpenButton
															@label={{openLabel
																item
															}}
															@onOpen={{fn
																this.openItem
																item
															}}
														>
															<span
															>{{item.name}}</span>
														</RowOpenButton>
													{{else}}
														<span
														>{{item.name}}</span>
													{{/if}}
												</div>
											</td>
										{{else if
											(eq
												columnId
												"brand"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-muted-foreground"
												}}
											>
												{{if
													item.brand
													item.brand
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"model"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-muted-foreground"
												}}
											>
												{{if
													item.model
													item.model
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"category"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{categories
													item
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
													@variant={{statusVariant
														item
													}}
												>
													{{statusLabel
														item
													}}
												</Badge>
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
												{{euros
													item.deposit
												}}
											</td>
										{{else if
											(eq
												columnId
												"msrp"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{euros
													item.msrp
												}}
											</td>
										{{else if
											(eq
												columnId
												"description"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{if
													item.description
													item.description
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"packaging"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{if
													item.packaging
													item.packaging
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"manual"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{if
													item.manual
													item.manual
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"parts"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{if
													item.parts
													item.parts
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"copies"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{item.copies}}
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
												{{item.total_rentals}}
											</td>
										{{else if
											(eq
												columnId
												"internal_note"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm"
												}}
											>
												{{if
													item.internal_note
													item.internal_note
													"—"
												}}
											</td>
										{{else if
											(eq
												columnId
												"added_on"
											)
										}}
											<td
												class={{this.cellClass
													"px-4 py-3 text-sm text-muted-foreground"
												}}
											>
												{{localDate
													item.added_on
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
						{{this.observeScrollEnd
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
									"items.list.all-loaded"
								}}
							</p>
						</div>
					{{/unless}}
				{{else}}
					<EmptyState
						@entity="items"
						@hasSearch={{if
							this.debouncedSearch
							true
							false
						}}
					/>
				{{/if}}
			</div>

			<ItemDetailSheet
				@item={{this.selectedItem}}
				@open={{this.isSheetOpen}}
				@onOpenChange={{this.setSheetOpen}}
				@onSave={{this.handleItemSave}}
			/>
		</div>
	</template>
}
