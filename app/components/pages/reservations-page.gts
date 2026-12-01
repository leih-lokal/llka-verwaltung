/**
 * Reservations page
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import type RouterService from '@ember/routing/router-service';
import { service } from '@ember/service';
import type { TOC } from '@ember/component/template-only';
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
import { rentalTemplateFromReservation } from '@/lib/dashboard/rental-template';
import { reservationsFilterConfig } from '@/lib/filters/filter-configs';
import { ColumnVisibility, ListSort } from '@/lib/list/column-visibility';
import { ListFilters, sortRecords } from '@/lib/list/filters';
import { watchListQueryParams } from '@/lib/list/query-params';
import { reservationsColumnConfig } from '@/lib/tables/column-configs';
import { cn } from '@/lib/utils';
import { formatDateTime } from '@/lib/utils/formatting';
import type DbService from '@/services/db';
import type { RentalExpanded, ReservationExpanded } from '@/types';
import ArrowsUpFromLine from '~icons/lucide/arrows-up-from-line';
import Check from '~icons/lucide/check';
import CheckCircle2Icon from '~icons/lucide/circle-check';
import PlusIcon from '~icons/lucide/plus';
import UserPlus from '~icons/lucide/user-plus';
import X from '~icons/lucide/x';

/** Columns that can carry the row's open button, by preference */
const OPEN_BUTTON_COLUMNS = ['customer_name', 'otp', 'pickup'];

const HEADER_LABELS: Record<string, string> = {
  customer_name: 'Nutzer',
  items: 'Gegenstände',
  customer_phone: 'Telefon',
  pickup: 'Abholung',
  customer_email: 'Email',
  customer_iid: 'Nutzer-ID',
  comments: 'Kommentare',
  on_premises: 'Vor Ort',
};

const SEARCH_DEBOUNCE_MS = 500;

function paddedCustomerIid(reservation: ReservationExpanded) {
  return String(reservation.customer_iid).padStart(4, '0');
}

function hasName(reservation: ReservationExpanded) {
  return !!reservation.customer_name?.trim();
}

function openLabel(reservation: ReservationExpanded) {
  const name = reservation.customer_name?.trim();
  const who = !name
    ? reservation.customer_email || 'Keine E-Mail'
    : reservation.customer_iid
      ? `#${paddedCustomerIid(reservation)} ${name}`
      : name;
  return `Reservierung von ${who} (Abholung ${formatDateTime(reservation.pickup)}) öffnen`;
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
  @service declare db: DbService;
  @service declare router: RouterService;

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

  // The mock db answers at once
  isLoading = false;

  private searchTimer?: ReturnType<typeof setTimeout>;

  constructor(owner: Owner, args: object) {
    super(owner, args);

    watchListQueryParams(this, this.router, 'reservations', {
      onNew: this.newReservation,
      onOpen: (id) => {
        const reservation = this.db.find<ReservationExpanded>(
          'reservations',
          id,
        );
        if (reservation) this.openReservation(reservation);
      },
    });
  }

  willDestroy() {
    super.willDestroy();
    clearTimeout(this.searchTimer);
  }

  get reservations(): ReservationExpanded[] {
    return sortRecords(
      (this.db.reservations as ReservationExpanded[]).filter((reservation) =>
        this.filters.matches(reservation, this.debouncedSearch),
      ),
      this.sort.sortField,
    );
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

  convertToRental = (reservation: ReservationExpanded) => {
    this.isSheetOpen = false;
    this.rentalFromReservation = {
      ...rentalTemplateFromReservation(this.db, reservation),
      remark: reservation.comments || '',
    };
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
  };

  <template>
    <div class="h-full flex flex-col">
      <div class="border-b-2 border-primary bg-background p-4">
        <div class="flex gap-2">
          <Button @size="sm" @class="h-10" {{on "click" this.newReservation}}>
            <PlusIcon class="size-4 mr-2" />
            Neu
          </Button>
          <FilterPopover
            @open={{this.filters.isFilterPopoverOpen}}
            @onOpenChange={{this.filters.setIsFilterPopoverOpen}}
            @statusFilters={{reservationsFilterConfig.statusFilters}}
            @dateFilters={{reservationsFilterConfig.dateFilters}}
            @categoryFilters={{reservationsFilterConfig.categoryFilters}}
            @activeFilters={{this.filters.activeFilters}}
            @onAddFilter={{this.filters.addFilter}}
            @onRemoveFilter={{this.filters.removeFilter}}
            @onClearAll={{this.filters.clearAllFilters}}
          >
            <div class="flex-1">
              <SearchBar
                @value={{this.searchQuery}}
                @onChange={{this.setSearchQuery}}
                @placeholder="Reservierungen suchen..."
                @disabled={{this.isLoading}}
                @filters={{this.filters.activeFilters}}
                @onRemoveFilter={{this.filters.removeFilter}}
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
          <div role="status" class="flex items-center justify-center py-8">
            <div
              aria-hidden="true"
              class="h-8 w-8 animate-spin border-4 border-primary border-t-transparent"
            ></div>
            <span class="sr-only">Lädt…</span>
          </div>
        {{else if this.reservations.length}}
          <table class="w-full">
            <thead>
              <tr class="border-b-2 border-primary">
                {{#each this.headerCells key="id" as |cell|}}
                  {{#if (eq cell.id "status")}}
                    <th
                      class={{this.headerCellClass}}
                      aria-sort={{cell.ariaSort}}
                    >
                      <button
                        type="button"
                        class="flex items-center gap-1 hover:text-primary transition-colors"
                        title="Status"
                        {{on "click" (fn this.sort.toggle cell.id)}}
                      >
                        <CheckCircle2Icon class="size-4" />
                      </button>
                    </th>
                  {{else if (eq cell.id "is_new_customer")}}
                    <th
                      class={{this.headerCellClass}}
                      aria-sort={{cell.ariaSort}}
                    >
                      <SortableHeader
                        @ariaLabel="Neunutzer"
                        @sortDirection={{cell.direction}}
                        @onSort={{fn this.sort.toggle cell.id}}
                      >
                        <UserPlus class="size-4" />
                      </SortableHeader>
                    </th>
                  {{else if (eq cell.id "otp")}}
                    <th class={{this.headerCellClass}}>
                      <span class="text-sm font-medium">OTP</span>
                    </th>
                  {{else if (eq cell.id "actions")}}
                    <th class={{this.cellClass "px-4 py-2 text-center"}}>
                      <span class="text-sm font-medium">Aktionen</span>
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
              {{#each this.reservations key="id" as |reservation|}}
                {{! template-lint-disable no-invalid-interactive }}
                <tr
                  class="border-b hover:bg-muted/50 transition-colors cursor-pointer"
                  {{on "click" (fn this.openReservation reservation)}}
                >
                  {{#each this.columns.orderedVisibleColumns as |columnId|}}
                    {{#if (eq columnId "customer_name")}}
                      <td class={{this.cellClass "px-4 py-3"}}>
                        <Openable
                          @active={{eq columnId this.openColumnId}}
                          @label={{openLabel reservation}}
                          @onOpen={{fn this.openReservation reservation}}
                        >
                          {{#if (hasName reservation)}}
                            {{#if reservation.customer_iid}}
                              <span class="font-medium">
                                <span
                                  class="font-mono text-primary mr-2"
                                >#{{paddedCustomerIid reservation}}</span>
                                {{reservation.customer_name}}
                              </span>
                            {{else}}
                              <span
                                class="font-medium"
                              >{{reservation.customer_name}}</span>
                            {{/if}}
                          {{else}}
                            <span class="flex items-center gap-2">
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
                                  "Keine E-Mail"
                                }}
                              </span>
                            </span>
                          {{/if}}
                        </Openable>
                      </td>
                    {{else if (eq columnId "items")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{#if reservation.expand.items.length}}
                          {{#each
                            reservation.expand.items key="id"
                            as |reserved|
                          }}
                            <span class="inline-block mr-2">
                              <FormattedId
                                @id={{reserved.iid}}
                                @size="md"
                                @class="mr-2"
                              />
                              {{reserved.name}}
                            </span>
                          {{/each}}
                        {{else}}
                          {{reservation.items.length}}
                          Gegenstände
                        {{/if}}
                      </td>
                    {{else if (eq columnId "customer_phone")}}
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
                    {{else if (eq columnId "pickup")}}
                      <td
                        class={{this.cellClass
                          "px-4 py-3 text-sm text-muted-foreground"
                        }}
                      >
                        <Openable
                          @active={{eq columnId this.openColumnId}}
                          @label={{openLabel reservation}}
                          @onOpen={{fn this.openReservation reservation}}
                        >
                          {{formatDateTime reservation.pickup}}
                        </Openable>
                      </td>
                    {{else if (eq columnId "status")}}
                      <td class={{this.cellClass "px-4 py-3"}}>
                        <Badge
                          @variant={{if reservation.done "default" "outline"}}
                        >
                          {{if reservation.done "Erledigt" "Offen"}}
                        </Badge>
                      </td>
                    {{else if (eq columnId "customer_email")}}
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
                    {{else if (eq columnId "customer_iid")}}
                      <td
                        class={{this.cellClass "px-4 py-3 text-sm font-mono"}}
                      >
                        {{#if reservation.customer_iid}}
                          {{paddedCustomerIid reservation}}
                        {{else}}
                          —
                        {{/if}}
                      </td>
                    {{else if (eq columnId "is_new_customer")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{#if reservation.is_new_customer}}
                          <Check class="size-4 text-green-600" />
                        {{else}}
                          <X class="size-4 text-muted-foreground" />
                        {{/if}}
                        <span class="sr-only">{{if
                            reservation.is_new_customer
                            "Ja"
                            "Nein"
                          }}</span>
                      </td>
                    {{else if (eq columnId "comments")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{if reservation.comments reservation.comments "—"}}
                      </td>
                    {{else if (eq columnId "on_premises")}}
                      <td class={{this.cellClass "px-4 py-3 text-sm"}}>
                        {{#if reservation.on_premises}}
                          <Check class="size-4 text-green-600" />
                        {{else}}
                          <X class="size-4 text-muted-foreground" />
                        {{/if}}
                        <span class="sr-only">{{if
                            reservation.on_premises
                            "Ja"
                            "Nein"
                          }}</span>
                      </td>
                    {{else if (eq columnId "otp")}}
                      <td
                        class={{this.cellClass
                          "px-4 py-3 text-base font-mono font-semibold text-primary"
                        }}
                      >
                        <Openable
                          @active={{eq columnId this.openColumnId}}
                          @label={{openLabel reservation}}
                          @onOpen={{fn this.openReservation reservation}}
                        >
                          {{otpText reservation}}
                        </Openable>
                      </td>
                    {{else if (eq columnId "actions")}}
                      <td
                        class={{this.cellClass "px-4 py-3"}}
                        {{on "click" stopPropagation}}
                      >
                        <div class="flex justify-center">
                          <Button
                            @size="sm"
                            @variant="default"
                            @class="h-8"
                            title="In Ausleihe umwandeln"
                            {{on "click" (fn this.convertToRental reservation)}}
                          >
                            <ArrowsUpFromLine class="h-4 w-4" />
                          </Button>
                        </div>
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
              Alle Reservierungen geladen
            </p>
          </div>
        {{else}}
          <EmptyState
            @entity="reservations"
            @hasSearch={{if this.debouncedSearch true false}}
          />
        {{/if}}
      </div>

      <ReservationDetailSheet
        @reservation={{this.selectedReservation}}
        @open={{this.isSheetOpen}}
        @onOpenChange={{this.setSheetOpen}}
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
