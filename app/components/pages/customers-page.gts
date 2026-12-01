/**
 * Customers page
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import type RouterService from '@ember/routing/router-service';
import { service } from '@ember/service';
import { eq } from 'ember-truth-helpers';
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
import { customersFilterConfig } from '@/lib/filters/filter-configs';
import { ColumnVisibility, ListSort } from '@/lib/list/column-visibility';
import { ListFilters, sortRecords } from '@/lib/list/filters';
import { watchListQueryParams } from '@/lib/list/query-params';
import { customersColumnConfig } from '@/lib/tables/column-configs';
import { cn } from '@/lib/utils';
import type DbService from '@/services/db';
import { HighlightColor, type Customer, type CustomerWithStats } from '@/types';
import History from '~icons/lucide/rotate-ccw-clock';
import Mail from '~icons/lucide/mail';
import Package from '~icons/lucide/package';
import Plus from '~icons/lucide/plus';

/** Columns that can carry the row's open button, by preference */
const OPEN_BUTTON_COLUMNS = ['iid', 'name'];

const HEADER_LABELS: Record<string, string> = {
  iid: 'ID',
  name: 'Name',
  email: 'Email',
  phone: 'Telefon',
  street: 'Straße',
  postal_code: 'PLZ',
  city: 'Stadt',
  registered_on: 'Registriert',
  renewed_on: 'Verlängert',
  remark: 'Bemerkung',
};

const SEARCH_DEBOUNCE_MS = 500;

function paddedIid(customer: Customer) {
  return String(customer.iid).padStart(4, '0');
}

function openLabel(customer: Customer) {
  return `Kund:in ${paddedIid(customer)} ${customer.firstname} ${customer.lastname} öffnen`;
}

function localDate(value?: string) {
  return value ? new Date(value).toLocaleDateString('de-DE') : '—';
}

function rowClass(customer: Customer) {
  return `hover:bg-muted/50 transition-colors cursor-pointer ${
    customer.highlight_color &&
    customer.highlight_color !== HighlightColor.Green
      ? `border-b-4 ${
          getHighlightColorClasses(customer.highlight_color)?.rowBorder ??
          'border-b-blue-500'
        }`
      : 'border-b'
  }`;
}

export class CustomersPage extends Component {
  @service declare db: DbService;
  @service declare router: RouterService;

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

  // The mock db answers at once
  isLoading = false;

  private searchTimer?: ReturnType<typeof setTimeout>;

  constructor(owner: Owner, args: object) {
    super(owner, args);

    watchListQueryParams(this, this.router, 'customers', {
      onNew: this.newCustomer,
      onOpen: (id) => {
        const customer = this.db.find<Customer>('customers', id);
        if (customer) this.openCustomer(customer);
      },
    });
  }

  willDestroy() {
    super.willDestroy();
    clearTimeout(this.searchTimer);
  }

  get customers(): CustomerWithStats[] {
    const { rentals } = this.db;
    const listed = this.db.customers.filter((customer) =>
      this.filters.matches(customer, this.debouncedSearch),
    );
    return sortRecords(listed, this.sort.sortField).map((customer) => {
      const own = rentals.filter((rental) => rental.customer === customer.id);
      return {
        ...customer,
        active_rentals: own.filter((rental) => !rental.returned_on).length,
        total_rentals: own.length,
      };
    });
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

  openCustomer = (customer: Customer) => {
    // The list rows carry stats; the sheet takes the stored record
    this.selectedCustomer =
      this.db.find<Customer>('customers', customer.id) ?? customer;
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
      <div class="border-b-2 border-primary bg-background p-4">
        <div class="flex gap-2">
          <Button @size="sm" @class="h-10" {{on "click" this.newCustomer}}>
            <Plus class="size-4 mr-2" />
            Neu
          </Button>
          <FilterPopover
            @open={{this.filters.isFilterPopoverOpen}}
            @onOpenChange={{this.filters.setIsFilterPopoverOpen}}
            @dateFilters={{customersFilterConfig.dateFilters}}
            @categoryFilters={{customersFilterConfig.categoryFilters}}
            @activeFilters={{this.filters.activeFilters}}
            @onAddFilter={{this.filters.addFilter}}
            @onRemoveFilter={{this.filters.removeFilter}}
            @onClearAll={{this.filters.clearAllFilters}}
          >
            <div class="flex-1">
              <SearchBar
                @value={{this.searchQuery}}
                @onChange={{this.setSearchQuery}}
                @placeholder="Kund:innen suchen..."
                @filters={{this.filters.activeFilters}}
                @onRemoveFilter={{this.filters.removeFilter}}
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
          <div role="status" class="flex items-center justify-center py-8">
            <div
              aria-hidden="true"
              class="h-8 w-8 animate-spin border-4 border-primary border-t-transparent"
            ></div>
            <span class="sr-only">Lädt…</span>
          </div>
        {{else if this.customers.length}}
          <table class="w-full">
            <thead>
              <tr class="border-b-2 border-primary">
                {{#each this.headerCells key="id" as |cell|}}
                  {{#if (eq cell.id "active_rentals")}}
                    <th class={{this.headerCellClass}} title="Aktive Ausleihen">
                      <Package class="size-4" />
                    </th>
                  {{else if (eq cell.id "total_rentals")}}
                    <th class={{this.headerCellClass}} title="Gesamt Ausleihen">
                      <History class="size-4" />
                    </th>
                  {{else if (eq cell.id "newsletter")}}
                    <th
                      class={{this.headerCellClass}}
                      title="Newsletter"
                      aria-sort={{cell.ariaSort}}
                    >
                      <SortableHeader
                        @ariaLabel="Newsletter"
                        @sortDirection={{cell.direction}}
                        @onSort={{fn this.sort.toggle cell.id}}
                      >
                        <Mail class="size-4" />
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
                      />
                    </th>
                  {{/if}}
                {{/each}}
              </tr>
            </thead>
            <tbody>
              {{#each this.customers key="id" as |customer|}}
                {{! template-lint-disable no-invalid-interactive }}
                <tr
                  class={{rowClass customer}}
                  {{on "click" (fn this.openCustomer customer)}}
                >
                  {{#each this.columns.orderedVisibleColumns as |columnId|}}
                    {{#if (eq columnId "iid")}}
                      <td
                        class={{this.cellClass "px-4 py-3 font-mono text-sm"}}
                      >
                        {{#if (eq this.openColumnId "iid")}}
                          <RowOpenButton
                            @label={{openLabel customer}}
                            @onOpen={{fn this.openCustomer customer}}
                          >
                            {{paddedIid customer}}
                          </RowOpenButton>
                        {{else}}
                          {{paddedIid customer}}
                        {{/if}}
                      </td>
                    {{else if (eq columnId "name")}}
                      <td class={{this.cellClass "px-4 py-3"}}>
                        <div class="flex items-center gap-2">
                          <HighlightMarker
                            @color={{customer.highlight_color}}
                            @meanings={{CUSTOMER_HIGHLIGHT_MEANINGS}}
                          />
                          {{#if (eq this.openColumnId "name")}}
                            <RowOpenButton
                              @label={{openLabel customer}}
                              @onOpen={{fn this.openCustomer customer}}
                            >
                              <span>{{customer.firstname}}
                                {{customer.lastname}}</span>
                            </RowOpenButton>
                          {{else}}
                            <span>{{customer.firstname}}
                              {{customer.lastname}}</span>
                          {{/if}}
                        </div>
                      </td>
                    {{else if (eq columnId "email")}}
                      <td
                        class={{this.cellClass
                          "px-4 py-3 text-sm text-muted-foreground"
                        }}
                      >
                        {{if customer.email customer.email "—"}}
                      </td>
                    {{else if (eq columnId "phone")}}
                      <td
                        class={{this.cellClass
                          "px-4 py-3 text-sm text-muted-foreground"
                        }}
                      >
                        {{if customer.phone customer.phone "—"}}
                      </td>
                    {{else if (eq columnId "active_rentals")}}
                      <td
                        class={{this.cellClass "px-4 py-3 text-sm text-center"}}
                      >
                        {{customer.active_rentals}}
                      </td>
                    {{else if (eq columnId "total_rentals")}}
                      <td
                        class={{this.cellClass "px-4 py-3 text-sm text-center"}}
                      >
                        {{customer.total_rentals}}
                      </td>
                    {{else if (eq columnId "street")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{if customer.street customer.street "—"}}
                      </td>
                    {{else if (eq columnId "postal_code")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{if customer.postal_code customer.postal_code "—"}}
                      </td>
                    {{else if (eq columnId "city")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{if customer.city customer.city "—"}}
                      </td>
                    {{else if (eq columnId "registered_on")}}
                      <td
                        class={{this.cellClass
                          "px-4 py-3 text-sm text-muted-foreground"
                        }}
                      >
                        {{localDate customer.registered_on}}
                      </td>
                    {{else if (eq columnId "renewed_on")}}
                      <td
                        class={{this.cellClass
                          "px-4 py-3 text-sm text-muted-foreground"
                        }}
                      >
                        {{localDate customer.renewed_on}}
                      </td>
                    {{else if (eq columnId "newsletter")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{if customer.newsletter "Ja" "Nein"}}
                      </td>
                    {{else if (eq columnId "remark")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{if customer.remark customer.remark "—"}}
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
              Alle Kund:innen geladen
            </p>
          </div>
        {{else}}
          <EmptyState
            @entity="customers"
            @hasSearch={{if this.debouncedSearch true false}}
          />
        {{/if}}
      </div>

      <CustomerDetailSheet
        @customer={{this.selectedCustomer}}
        @open={{this.isSheetOpen}}
        @onOpenChange={{this.setSheetOpen}}
      />
    </div>
  </template>
}
