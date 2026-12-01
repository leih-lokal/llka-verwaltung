/**
 * Rentals page
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import type { TOC } from '@ember/component/template-only';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import type RouterService from '@ember/routing/router-service';
import { service } from '@ember/service';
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
import { ListFilters, sortRecords } from '@/lib/list/filters';
import { watchListQueryParams } from '@/lib/list/query-params';
import { buildRentalRow, type RentalRow } from '@/lib/rentals/list-rows';
import { createRentalTemplate } from '@/lib/rentals/sheet-template';
import { rentalsColumnConfig } from '@/lib/tables/column-configs';
import { cn } from '@/lib/utils';
import { formatDate } from '@/lib/utils/formatting';
import type DbService from '@/services/db';
import type { RentalExpanded } from '@/types';
import BadgeCheck from '~icons/lucide/badge-check';
import Check from '~icons/lucide/check';
import ChevronLeft from '~icons/lucide/chevron-left';
import ChevronRight from '~icons/lucide/chevron-right';
import Coins from '~icons/lucide/coins';
import Plus from '~icons/lucide/plus';
import Smile from '~icons/lucide/smile';
import Wallet from '~icons/lucide/wallet';

/** Columns that can carry the row's open button, by preference */
const OPEN_BUTTON_COLUMNS = ['customer', 'rented_on'];

const HEADER_LABELS: Record<string, string> = {
  customer: 'Nutzer',
  items: 'Gegenstände',
  rented_on: 'Ausgeliehen',
  expected_on: 'Erwartet',
  returned_on: 'Zurück',
  extended_on: 'Verlängert',
  remark: 'Bemerkung',
};

const SEARCH_DEBOUNCE_MS = 500;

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
  @service declare db: DbService;
  @service declare router: RouterService;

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

  // The mock db answers at once
  isLoading = false;

  private searchTimer?: ReturnType<typeof setTimeout>;

  constructor(owner: Owner, args: object) {
    super(owner, args);

    watchListQueryParams(this, this.router, 'rentals', {
      onNew: this.newRentalFromQuery,
      onOpen: (id) => {
        const rental = this.db.find<RentalExpanded>('rentals', id);
        if (rental) this.openRental(rental);
      },
    });
  }

  willDestroy() {
    super.willDestroy();
    clearTimeout(this.searchTimer);
  }

  get rows(): RentalRow[] {
    const listed = this.db.rentals.filter((rental) =>
      this.filters.matches(rental, this.debouncedSearch),
    );
    return sortRecords(listed, this.sort.sortField).map(buildRentalRow);
  }

  get headerCells() {
    return this.columns.orderedVisibleColumns.map((id) => {
      const direction = this.sort.direction(id);
      return {
        id,
        label: HEADER_LABELS[id],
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

  // ?action=new, with optional pre-fill parameters of a reservation conversion
  newRentalFromQuery = () => {
    const params = (this.router.currentRoute?.queryParams ?? {}) as Record<
      string,
      string | undefined
    >;
    const customerIid = params['customer_iid'];
    const itemIds = params['item_ids'];
    if (!customerIid && !itemIds) {
      this.newRental();
      return;
    }

    this.selectedRental = createRentalTemplate(this.db, {
      customerIid: customerIid ? parseInt(customerIid, 10) : undefined,
      itemIids: itemIds?.split(',').map((id) => parseInt(id, 10)),
      pickup: params['pickup'] || undefined,
    });
    this.sourceReservationId = params['from_reservation'] || undefined;
    this.isSheetOpen = true;
  };

  // A closed sheet forgets the reservation being converted, so a later,
  // unrelated rental can't mark it done
  setSheetOpen = (open: boolean) => {
    this.isSheetOpen = open;
    if (!open) this.sourceReservationId = undefined;
  };

  handleRentalSave = () => {
    this.sourceReservationId = undefined;
  };

  <template>
    <div class="h-full flex flex-col">
      <div class="border-b-2 border-primary bg-background p-4">
        <div class="flex gap-2">
          <Button @size="sm" @class="h-10" {{on "click" this.newRental}}>
            <Plus class="size-4 mr-2" />
            Neu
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
                @placeholder="Leihvorgänge suchen..."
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
          <div role="status" class="flex items-center justify-center py-8">
            <div
              aria-hidden="true"
              class="h-8 w-8 animate-spin border-4 border-primary border-t-transparent"
            ></div>
            <span class="sr-only">Lädt…</span>
          </div>
        {{else if this.rows.length}}
          <table class="w-full">
            <thead>
              <tr class="border-b-2 border-primary">
                {{#each this.headerCells key="id" as |cell|}}
                  {{#if (eq cell.id "status")}}
                    <th class={{this.headerCellClass}} title="Status">
                      <BadgeCheck class="size-4" />
                    </th>
                  {{else if (eq cell.id "deposit")}}
                    <th
                      class={{this.headerCellClass}}
                      aria-sort={{cell.ariaSort}}
                    >
                      <button
                        type="button"
                        disabled={{this.isLoading}}
                        class="flex items-center gap-1 hover:text-primary transition-colors"
                        title="Kaution"
                        {{on "click" (fn this.sort.toggle cell.id)}}
                      >
                        <Coins class="size-4" />
                      </button>
                    </th>
                  {{else if (eq cell.id "deposit_back")}}
                    <th
                      class={{this.headerCellClass}}
                      aria-sort={{cell.ariaSort}}
                    >
                      <button
                        type="button"
                        disabled={{this.isLoading}}
                        class="flex items-center gap-1 hover:text-primary transition-colors"
                        title="Kaution zurück"
                        {{on "click" (fn this.sort.toggle cell.id)}}
                      >
                        <Wallet class="size-4" />
                      </button>
                    </th>
                  {{else if (eq cell.id "employee")}}
                    <th
                      class={{this.headerCellClass}}
                      aria-sort={{cell.ariaSort}}
                    >
                      <SortableHeader
                        @ariaLabel="Mitarbeiter Ausgabe"
                        @sortDirection={{cell.direction}}
                        @onSort={{fn this.sort.toggle cell.id}}
                        @disabled={{this.isLoading}}
                      >
                        <div class="flex items-center gap-1">
                          <Smile class="size-4" />
                          <ChevronRight class="size-4" />
                        </div>
                      </SortableHeader>
                    </th>
                  {{else if (eq cell.id "employee_back")}}
                    <th
                      class={{this.headerCellClass}}
                      aria-sort={{cell.ariaSort}}
                    >
                      <SortableHeader
                        @ariaLabel="Mitarbeiter Rücknahme"
                        @sortDirection={{cell.direction}}
                        @onSort={{fn this.sort.toggle cell.id}}
                        @disabled={{this.isLoading}}
                      >
                        <div class="flex items-center gap-1">
                          <Smile class="size-4" />
                          <ChevronLeft class="size-4" />
                        </div>
                      </SortableHeader>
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
                        @disabled={{this.isLoading}}
                      />
                    </th>
                  {{/if}}
                {{/each}}
              </tr>
            </thead>
            <tbody>
              {{#each this.rows key="rental.id" as |row|}}
                {{! template-lint-disable no-invalid-interactive }}
                <tr
                  class="border-b hover:bg-muted/50 transition-colors cursor-pointer"
                  style={{row.style}}
                  {{on "click" (fn this.openRental row.rental)}}
                >
                  {{#each this.columns.orderedVisibleColumns as |columnId|}}
                    {{#if (eq columnId "customer")}}
                      <td class={{this.cellClass "px-4 py-3"}}>
                        <Openable
                          @active={{eq this.openColumnId "customer"}}
                          @label={{row.openLabel}}
                          @onOpen={{fn this.openRental row.rental}}
                        >
                          {{#if row.customer}}
                            <span class="font-medium">
                              <span
                                class="font-mono text-primary font-semibold mr-2"
                              >
                                {{~row.customerIid~}}
                              </span>
                              {{~row.customer.firstname}}
                              {{row.customer.lastname}}
                            </span>
                          {{else}}
                            <span class="text-muted-foreground">—</span>
                          {{/if}}
                        </Openable>
                      </td>
                    {{else if (eq columnId "items")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{#if row.items.length}}
                          <div class="space-y-1">
                            {{#each row.items key="item.id" as |entry|}}
                              <span class="inline-block mr-2">
                                <FormattedId
                                  @id={{entry.item.iid}}
                                  @size="md"
                                  @class="mr-2"
                                />
                                {{~entry.item.name~}}
                                {{#if (gt entry.copyCount 1)~}}
                                  <span
                                    class="ml-1 text-xs text-neutral-600 font-medium"
                                  >
                                    {{~! ~}}(×{{entry.copyCount}}){{~! ~}}
                                  </span>
                                {{~/if~}}
                                {{#if entry.hasPartialReturn~}}
                                  <span
                                    class="ml-1 text-xs font-semibold text-green-800"
                                  >
                                    {{~entry.returnedCount}}/{{entry.copyCount}}
                                    zurück{{~! ~}}
                                  </span>
                                {{~/if~}}
                                {{#if entry.isReturned~}}
                                  <Check
                                    stroke-width="4"
                                    class="inline-block ml-1 size-3.5 text-green-700"
                                  />
                                  <span class="sr-only">zurückgegeben</span>
                                {{~/if~}}
                              </span>
                            {{/each}}
                          </div>
                        {{else}}
                          {{row.rental.items.length}}
                          Gegenstände
                        {{/if}}
                      </td>
                    {{else if (eq columnId "rented_on")}}
                      <td
                        class={{this.cellClass
                          "px-4 py-3 text-sm text-neutral-600"
                        }}
                      >
                        <Openable
                          @active={{eq this.openColumnId "rented_on"}}
                          @label={{row.openLabel}}
                          @onOpen={{fn this.openRental row.rental}}
                        >
                          {{formatDate row.rental.rented_on}}
                        </Openable>
                      </td>
                    {{else if (eq columnId "expected_on")}}
                      <td
                        class={{this.cellClass
                          "px-4 py-3 text-sm text-neutral-600"
                        }}
                      >
                        {{formatDate row.rental.expected_on}}
                      </td>
                    {{else if (eq columnId "returned_on")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{dateOrDash row.rental.returned_on}}
                      </td>
                    {{else if (eq columnId "status")}}
                      <td class={{this.cellClass "px-4 py-3"}}>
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
                    {{else if (eq columnId "extended_on")}}
                      <td
                        class={{this.cellClass
                          "px-4 py-3 text-sm text-neutral-600"
                        }}
                      >
                        {{dateOrDash row.rental.extended_on}}
                      </td>
                    {{else if (eq columnId "deposit")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{euroOrDash row.rental.deposit}}
                      </td>
                    {{else if (eq columnId "deposit_back")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{euroOrDash row.rental.deposit_back}}
                      </td>
                    {{else if (eq columnId "remark")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{if row.rental.remark row.rental.remark "—"}}
                      </td>
                    {{else if (eq columnId "employee")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{if row.rental.employee row.rental.employee "—"}}
                      </td>
                    {{else if (eq columnId "employee_back")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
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

          <div class="h-4"></div>

          <div role="status"></div>

          <div class="text-center py-4">
            <p class="text-sm text-muted-foreground">
              Alle Leihvorgänge geladen
            </p>
          </div>
        {{else}}
          <EmptyState
            @entity="rentals"
            @hasSearch={{if this.debouncedSearch true false}}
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
