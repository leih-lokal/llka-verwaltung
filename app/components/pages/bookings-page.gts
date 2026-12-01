/**
 * Bookings page — spreadsheet-like grid for managing protected item bookings
 */

import { on } from '@ember/modifier';
import { service } from '@ember/service';
import Component from '@glimmer/component';
import { cached, tracked } from '@glimmer/tracking';

import { BookingDetailPopover } from '@/components/bookings/booking-detail-popover';
import { BookingGrid } from '@/components/bookings/booking-grid';
import { BookingToolbar } from '@/components/bookings/booking-toolbar';
import { CreateBookingDialog } from '@/components/bookings/create-booking-dialog';
import { CustomerPickerPopover } from '@/components/bookings/customer-picker-popover';
import { RentalDetailSheet } from '@/components/detail-sheets/rental-detail-sheet';
import { BookingGridState } from '@/lib/bookings/booking-grid-state';
import {
  BookingConflictError,
  createBookings,
} from '@/lib/bookings/create-bookings';
import { buildRentalFromBooking } from '@/lib/bookings/rental-from-booking';
import { BookingStatus } from '@/types';

import type DbService from '@/services/db';
import type ToastService from '@/services/toast';
import type { BookingExpanded, Customer, RentalExpanded } from '@/types';

import CalendarRange from '~icons/lucide/calendar-range';
import Loader2 from '~icons/lucide/loader-circle';

interface Position {
  x: number;
  y: number;
}

interface PendingBooking {
  columnKeys: string[];
  startDate: Date;
  endDate: Date;
  itemId: string;
  /** Total copies for multi-copy items (shows quantity picker) */
  maxCopies?: number;
}

/** Format a local Date as "YYYY-MM-DD 00:00:00.000Z" without UTC shift */
function toDateString(d: Date): string {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, '0');
  const day = String(d.getDate()).padStart(2, '0');
  return `${y}-${m}-${day} 00:00:00.000Z`;
}

class BookingsPage extends Component {
  @service declare db: DbService;
  @service declare toast: ToastService;

  @cached
  get grid() {
    return new BookingGridState(this.db);
  }

  @tracked pickerOpen = false;
  @tracked pickerAnchor: Position | null = null;
  @tracked pendingBooking: PendingBooking | null = null;

  @tracked selectedBooking: BookingExpanded | null = null;
  @tracked detailOpen = false;
  @tracked detailAnchor: Position | null = null;

  @tracked createDialogOpen = false;

  @tracked rentalFromBooking: RentalExpanded | null = null;
  @tracked isRentalSheetOpen = false;

  get sourceBookingId() {
    return this.rentalFromBooking && !this.rentalFromBooking.id
      ? this.selectedBooking?.id
      : undefined;
  }

  // The popovers close on a click outside; closing on mousedown lets the same
  // press open the popover for another block or a new drag (Radix behaviour)
  closePopovers = () => {
    if (this.pickerOpen) this.setPickerOpen(false);
    if (this.detailOpen) this.detailOpen = false;
  };

  handleCreateBooking = (
    columnKeys: string[],
    startDate: Date,
    endDate: Date,
    mousePosition: Position,
  ) => {
    const col = this.grid.columns.find((c) => c.key === columnKeys[0]);
    if (!col) return;
    this.pendingBooking = {
      columnKeys,
      startDate,
      endDate,
      itemId: col.item.id,
      maxCopies: col.totalCopies > 1 ? col.totalCopies : undefined,
    };
    this.pickerAnchor = mousePosition;
    this.pickerOpen = true;
  };

  handleCustomerSelected = (
    customer: Customer | null,
    manualName?: string,
    quantity?: number,
  ) => {
    const pending = this.pendingBooking;
    if (!pending) return;

    const count = quantity ?? pending.columnKeys.length;
    const customerName = customer
      ? `${customer.firstname} ${customer.lastname}`
      : manualName || '';

    if (!customerName) {
      this.toast.error('Bitte einen Kundennamen eingeben');
      return;
    }

    try {
      // One booking per copy; refused if the copies aren't free
      const item = this.grid.items.find((i) => i.id === pending.itemId);
      createBookings(
        this.db,
        {
          item: pending.itemId,
          customer: customer?.id || '',
          customer_name: customerName,
          customer_phone: customer?.phone || '',
          customer_email: customer?.email || '',
          start_date: toDateString(pending.startDate),
          end_date: toDateString(pending.endDate),
          status: BookingStatus.Reserved,
        },
        count,
        item?.copies,
      );

      this.toast.success(
        count > 1 ? `${count} Buchungen erstellt` : 'Buchung erstellt',
      );
    } catch (err) {
      if (!(err instanceof BookingConflictError)) {
        console.error('Error creating booking:', err);
      }
      const message =
        (err instanceof Error ? err.message : null) ||
        'Fehler beim Erstellen der Buchung';
      this.toast.error(message);
    } finally {
      this.pendingBooking = null;
    }
  };

  handleBookingClick = (booking: BookingExpanded, position: Position) => {
    this.selectedBooking = booking;
    this.detailAnchor = position;
    this.detailOpen = true;
  };

  handleConvertToRental = (booking: BookingExpanded) => {
    this.detailOpen = false;

    // Active or returned booking with linked rental → open that rental
    if (booking.associated_rental) {
      const rental = this.db.find<RentalExpanded>(
        'rentals',
        booking.associated_rental,
      );
      if (!rental) {
        this.toast.error('Zugehörige Ausleihe nicht gefunden');
        return;
      }
      this.rentalFromBooking = rental;
      this.isRentalSheetOpen = true;
      return;
    }

    // Reserved booking → create a new rental pre-filled from booking
    this.rentalFromBooking = buildRentalFromBooking(this.db, booking);
    this.isRentalSheetOpen = true;
  };

  handleRentalSave = () => {
    this.isRentalSheetOpen = false;
    this.rentalFromBooking = null;
  };

  setPickerOpen = (open: boolean) => {
    this.pickerOpen = open;
    if (!open) this.pendingBooking = null;
  };

  setDetailOpen = (open: boolean) => {
    this.detailOpen = open;
  };

  setRentalSheetOpen = (open: boolean) => {
    this.isRentalSheetOpen = open;
  };

  setCreateDialogOpen = (open: boolean) => {
    this.createDialogOpen = open;
  };

  openCreateDialog = () => this.setCreateDialogOpen(true);
  closeCreateDialog = () => this.setCreateDialogOpen(false);

  <template>
    {{#if this.grid.unsupported}}
      <div
        class="h-full flex flex-col items-center justify-center gap-4 text-muted-foreground p-8"
      >
        <CalendarRange class="h-16 w-16 opacity-40" />
        <div class="text-center max-w-sm space-y-1">
          <p class="text-lg font-medium text-foreground">Buchungen nicht
            verfügbar</p>
          <p class="text-sm">
            Diese Funktion wird von deinem PocketBase-Server noch nicht
            unterstützt. Bitte erstelle eine
            <code
              class="bg-muted px-1 rounded text-xs"
            >booking</code>-Collection, um Buchungen zu nutzen.
          </p>
        </div>
      </div>
    {{else}}
      <div class="h-full flex flex-col" {{on "mousedown" this.closePopovers}}>
        <BookingToolbar
          @year={{this.grid.year}}
          @month={{this.grid.month}}
          @bookingSlots={{this.grid.bookingSlots}}
          @onPrevMonth={{this.grid.prevMonth}}
          @onNextMonth={{this.grid.nextMonth}}
          @onToday={{this.grid.goToToday}}
          @onCreateNew={{this.openCreateDialog}}
        />

        {{#if this.grid.isLoading}}
          <div class="flex-1 flex items-center justify-center">
            <Loader2 class="h-8 w-8 animate-spin text-muted-foreground" />
          </div>
        {{else}}
          <BookingGrid
            @dates={{this.grid.dates}}
            @columns={{this.grid.columns}}
            @bookingSlots={{this.grid.bookingSlots}}
            @onCreateBooking={{this.handleCreateBooking}}
            @onBookingClick={{this.handleBookingClick}}
          />
        {{/if}}

        <CustomerPickerPopover
          @open={{this.pickerOpen}}
          @onOpenChange={{this.setPickerOpen}}
          @anchorPosition={{this.pickerAnchor}}
          @onSelect={{this.handleCustomerSelected}}
          @maxCopies={{this.pendingBooking.maxCopies}}
        />

        <BookingDetailPopover
          @booking={{this.selectedBooking}}
          @open={{this.detailOpen}}
          @onOpenChange={{this.setDetailOpen}}
          @anchorPosition={{this.detailAnchor}}
          @onConvertToRental={{this.handleConvertToRental}}
        />

        <RentalDetailSheet
          @rental={{this.rentalFromBooking}}
          @open={{this.isRentalSheetOpen}}
          @onOpenChange={{this.setRentalSheetOpen}}
          @onSave={{this.handleRentalSave}}
          @sourceBookingId={{this.sourceBookingId}}
        />

        <CreateBookingDialog
          @open={{this.createDialogOpen}}
          @onOpenChange={{this.setCreateDialogOpen}}
          @items={{this.grid.items}}
          @onCreated={{this.closeCreateDialog}}
        />
      </div>
    {{/if}}
  </template>
}

export { BookingsPage };
