/**
 * Items page
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import type RouterService from '@ember/routing/router-service';
import { service } from '@ember/service';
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
import { enrichItemsWithStats } from '@/lib/items/list-stats';
import { ColumnVisibility, ListSort } from '@/lib/list/column-visibility';
import { ListFilters, sortRecords } from '@/lib/list/filters';
import { watchListQueryParams } from '@/lib/list/query-params';
import { itemsColumnConfig } from '@/lib/tables/column-configs';
import { cn } from '@/lib/utils';
import type DbService from '@/services/db';
import { ItemStatus, type Item, type ItemWithStats } from '@/types';
import Coins from '~icons/lucide/coins';
import Copy from '~icons/lucide/copy';
import History from '~icons/lucide/history';
import ImageIcon from '~icons/lucide/image';
import Plus from '~icons/lucide/plus';
import Wrench from '~icons/lucide/wrench';

/** Columns that can carry the row's open button, by preference */
const OPEN_BUTTON_COLUMNS = ['iid', 'name'];

const HEADER_LABELS: Record<string, string> = {
  iid: 'ID',
  name: 'Name',
  brand: 'Marke',
  model: 'Modell',
  category: 'Kategorie',
  status: 'Status',
  msrp: 'UVP',
  description: 'Beschreibung',
  packaging: 'Verpackung',
  manual: 'Anleitung',
  internal_note: 'Interne Notiz',
  added_on: 'Hinzugefügt',
};

const ICON_HEADER_TITLES: Record<string, string> = {
  deposit: 'Kaution/Tara',
  parts: 'Teile',
  copies: 'Exemplare',
};

const SEARCH_DEBOUNCE_MS = 500;

function openLabel(item: Item) {
  return `Gegenstand ${String(item.iid).padStart(4, '0')} ${item.name} öffnen`;
}

function rowClass(item: Item) {
  return `border-b hover:bg-muted/50 transition-colors cursor-pointer ${
    item.status !== ItemStatus.InStock ? 'text-muted-foreground bg-muted' : ''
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

function statusVariant(item: Item) {
  return ITEM_STATUS_COLORS[item.status];
}

function statusLabel(item: Item) {
  return getItemStatusLabel(item.status);
}

function localDate(value: string) {
  return new Date(value).toLocaleDateString('de-DE');
}

function stopPropagation(event: Event) {
  event.stopPropagation();
}

export class ItemsPage extends Component {
  @service declare db: DbService;
  @service declare router: RouterService;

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
        label: 'Status: NICHT Gelöscht',
        exclude: true,
      },
    ],
  });
  columns = new ColumnVisibility({
    entity: 'items',
    config: itemsColumnConfig,
  });
  sort = new ListSort(itemsColumnConfig);

  // The mock db answers at once
  isLoading = false;

  private searchTimer?: ReturnType<typeof setTimeout>;

  constructor(owner: Owner, args: object) {
    super(owner, args);

    watchListQueryParams(this, this.router, 'items', {
      onNew: this.newItem,
      onOpen: (id) => {
        const item = this.db.find<Item>('items', id);
        if (item) this.openItem(item);
      },
    });
  }

  willDestroy() {
    super.willDestroy();
    clearTimeout(this.searchTimer);
  }

  get items(): ItemWithStats[] {
    const listed = this.db.items.filter((item) =>
      this.filters.matches(item, this.debouncedSearch),
    );
    return enrichItemsWithStats(
      sortRecords(listed, this.sort.sortField),
      this.db.rentals,
    );
  }

  get headerCells() {
    return this.columns.orderedVisibleColumns.map((id) => {
      const direction = this.sort.direction(id);
      return {
        id,
        label: HEADER_LABELS[id],
        iconTitle: ICON_HEADER_TITLES[id],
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

  imageUrl = (item: Item) => this.db.itemImageUrl(item, item.images?.[0] ?? '');

  setSearchQuery = (value: string) => {
    this.searchQuery = value;
    clearTimeout(this.searchTimer);
    this.searchTimer = setTimeout(() => {
      this.debouncedSearch = value;
    }, SEARCH_DEBOUNCE_MS);
  };

  openItem = (item: Item) => {
    // The list rows carry stats; the sheet takes the stored record
    this.selectedItem = this.db.find<Item>('items', item.id) ?? item;
    this.isSheetOpen = true;
  };

  newItem = () => {
    this.selectedItem = null;
    this.isSheetOpen = true;
  };

  setSheetOpen = (open: boolean) => {
    this.isSheetOpen = open;
  };

  <template>
    <div class="h-full flex flex-col">
      <div class="border-b-2 border-primary bg-background p-4">
        <div class="flex gap-2">
          <Button @size="sm" @class="h-10" {{on "click" this.newItem}}>
            <Plus class="size-4 mr-2" />
            Neu
          </Button>
          <FilterPopover
            @open={{this.filters.isFilterPopoverOpen}}
            @onOpenChange={{this.filters.setIsFilterPopoverOpen}}
            @statusFilters={{itemsFilterConfig.statusFilters}}
            @dateFilters={{itemsFilterConfig.dateFilters}}
            @categoryFilters={{itemsFilterConfig.categoryFilters}}
            @numericFilters={{itemsFilterConfig.numericFilters}}
            @activeFilters={{this.filters.activeFilters}}
            @onAddFilter={{this.filters.addFilter}}
            @onRemoveFilter={{this.filters.removeFilter}}
            @onClearAll={{this.filters.clearAllFilters}}
          >
            <div class="flex-1">
              <SearchBar
                @value={{this.searchQuery}}
                @onChange={{this.setSearchQuery}}
                @placeholder="Gegenstände suchen..."
                @filters={{this.filters.activeFilters}}
                @onRemoveFilter={{this.filters.removeFilter}}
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
          <div role="status" class="flex items-center justify-center py-8">
            <div
              aria-hidden="true"
              class="h-8 w-8 animate-spin border-4 border-primary border-t-transparent"
            ></div>
            <span class="sr-only">Lädt…</span>
          </div>
        {{else if this.items.length}}
          <table class="w-full">
            <thead>
              <tr class="border-b-2 border-primary">
                {{#each this.headerCells key="id" as |cell|}}
                  {{#if (eq cell.id "images")}}
                    <th class={{this.headerCellClass}}>
                      <span class="text-sm font-medium">Bild</span>
                    </th>
                  {{else if (eq cell.id "total_rentals")}}
                    <th class={{this.headerCellClass}} title="Gesamt Ausleihen">
                      <History class="size-4" />
                    </th>
                  {{else if cell.iconTitle}}
                    <th
                      class={{this.headerCellClass}}
                      aria-sort={{cell.ariaSort}}
                    >
                      <button
                        type="button"
                        class="flex items-center gap-1 hover:text-primary transition-colors"
                        title={{cell.iconTitle}}
                        {{on "click" (fn this.sort.toggle cell.id)}}
                      >
                        {{#if (eq cell.id "deposit")}}<Coins
                            class="size-4"
                          />{{else if (eq cell.id "parts")}}<Wrench
                            class="size-4"
                          />{{else}}<Copy class="size-4" />{{/if}}
                      </button>
                    </th>
                  {{else if cell.label}}
                    <th
                      class={{this.headerCellClass}}
                      aria-sort={{cell.ariaSort}}
                    >
                      <SortableHeader
                        @label={{cell.label}}
                        @sortDirection={{cell.direction}}
                        @onSort={{fn this.sort.toggle cell.id}}
                      />
                    </th>
                  {{/if}}
                {{/each}}
              </tr>
            </thead>
            <tbody>
              {{#each this.items key="id" as |item|}}
                {{! template-lint-disable no-invalid-interactive }}
                <tr
                  class={{rowClass item}}
                  {{on "click" (fn this.openItem item)}}
                >
                  {{#each this.columns.orderedVisibleColumns as |columnId|}}
                    {{#if (eq columnId "iid")}}
                      <td class={{this.cellClass "px-4 py-3"}}>
                        {{#if (eq this.openColumnId "iid")}}
                          <RowOpenButton
                            @label={{openLabel item}}
                            @onOpen={{fn this.openItem item}}
                          >
                            <FormattedId @id={{item.iid}} @size="lg" />
                          </RowOpenButton>
                        {{else}}
                          <FormattedId @id={{item.iid}} @size="lg" />
                        {{/if}}
                      </td>
                    {{else if (eq columnId "images")}}
                      <td
                        class={{this.cellClass "px-4 py-3"}}
                        {{on "click" stopPropagation}}
                      >
                        {{#if (firstImage item)}}
                          <HoverCard @openDelay={{200}}>
                            <HoverCardTrigger @asChild={{true}} as |trigger|>
                              <div
                                class="w-10 h-10 rounded overflow-hidden border border-border cursor-pointer"
                                {{trigger.modifiers}}
                              >
                                <img
                                  src={{this.imageUrl item}}
                                  alt={{item.name}}
                                  class="w-full h-full object-cover"
                                  loading="lazy"
                                  decoding="async"
                                  width="40"
                                  height="40"
                                />
                              </div>
                            </HoverCardTrigger>
                            <HoverCardContent @class="w-80 p-2">
                              <img
                                src={{this.imageUrl item}}
                                alt={{item.name}}
                                class="w-full h-auto rounded"
                                loading="lazy"
                                decoding="async"
                                width="300"
                                height="300"
                              />
                              {{#if (hasSeveralImages item)}}
                                <p
                                  class="text-xs text-muted-foreground mt-2 text-center"
                                >
                                  {{moreImagesText item}}
                                </p>
                              {{/if}}
                            </HoverCardContent>
                          </HoverCard>
                        {{else}}
                          <div
                            class="w-10 h-10 rounded border border-dashed border-border flex items-center justify-center bg-muted/20"
                          >
                            <ImageIcon class="size-4 text-muted-foreground" />
                          </div>
                        {{/if}}
                      </td>
                    {{else if (eq columnId "name")}}
                      <td class={{this.cellClass "px-4 py-3 font-medium"}}>
                        <div class="flex items-center gap-2">
                          <HighlightMarker
                            @color={{item.highlight_color}}
                            @meanings={{ITEM_HIGHLIGHT_MEANINGS}}
                          />
                          {{#if (eq this.openColumnId "name")}}
                            <RowOpenButton
                              @label={{openLabel item}}
                              @onOpen={{fn this.openItem item}}
                            >
                              <span>{{item.name}}</span>
                            </RowOpenButton>
                          {{else}}
                            <span>{{item.name}}</span>
                          {{/if}}
                        </div>
                      </td>
                    {{else if (eq columnId "brand")}}
                      <td
                        class={{this.cellClass
                          "px-4 py-3 text-sm text-muted-foreground"
                        }}
                      >
                        {{if item.brand item.brand "—"}}
                      </td>
                    {{else if (eq columnId "model")}}
                      <td
                        class={{this.cellClass
                          "px-4 py-3 text-sm text-muted-foreground"
                        }}
                      >
                        {{if item.model item.model "—"}}
                      </td>
                    {{else if (eq columnId "category")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{categories item}}
                      </td>
                    {{else if (eq columnId "status")}}
                      <td class={{this.cellClass "px-4 py-3"}}>
                        <Badge @variant={{statusVariant item}}>
                          {{statusLabel item}}
                        </Badge>
                      </td>
                    {{else if (eq columnId "deposit")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{euros item.deposit}}
                      </td>
                    {{else if (eq columnId "msrp")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{euros item.msrp}}
                      </td>
                    {{else if (eq columnId "description")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{if item.description item.description "—"}}
                      </td>
                    {{else if (eq columnId "packaging")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{if item.packaging item.packaging "—"}}
                      </td>
                    {{else if (eq columnId "manual")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{if item.manual item.manual "—"}}
                      </td>
                    {{else if (eq columnId "parts")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{if item.parts item.parts "—"}}
                      </td>
                    {{else if (eq columnId "copies")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{item.copies}}
                      </td>
                    {{else if (eq columnId "total_rentals")}}
                      <td
                        class={{this.cellClass "px-4 py-3 text-sm text-center"}}
                      >
                        {{item.total_rentals}}
                      </td>
                    {{else if (eq columnId "internal_note")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{if item.internal_note item.internal_note "—"}}
                      </td>
                    {{else if (eq columnId "added_on")}}
                      <td
                        class={{this.cellClass
                          "px-4 py-3 text-sm text-muted-foreground"
                        }}
                      >
                        {{localDate item.added_on}}
                      </td>
                    {{/if}}
                  {{/each}}
                </tr>
              {{/each}}
            </tbody>
          </table>

          <div class="h-4"></div>

          <div role="status"></div>

          <div class="text-center py-4">
            <p class="text-sm text-muted-foreground">
              Alle Gegenstände geladen
            </p>
          </div>
        {{else}}
          <EmptyState
            @entity="items"
            @hasSearch={{if this.debouncedSearch true false}}
          />
        {{/if}}
      </div>

      <ItemDetailSheet
        @item={{this.selectedItem}}
        @open={{this.isSheetOpen}}
        @onOpenChange={{this.setSheetOpen}}
      />
    </div>
  </template>
}
