/**
 * Bookings page — spreadsheet-like grid for managing protected item bookings
 */

import { isDestroyed, isDestroying } from '@ember/destroyable';
import { on } from '@ember/modifier';
import { service } from '@ember/service';
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';

import { BookingDetailPopover } from '@/components/bookings/booking-detail-popover';
import { BookingGrid } from '@/components/bookings/booking-grid';
import { BookingToolbar } from '@/components/bookings/booking-toolbar';
import { CreateBookingDialog } from '@/components/bookings/create-booking-dialog';
import { CustomerPickerPopover } from '@/components/bookings/customer-picker-popover';
import { RentalDetailSheet } from '@/components/detail-sheets/rental-detail-sheet';
import { BookingConflictError, createBookings } from '@/lib/api/bookings';
import { BookingGridState } from '@/lib/bookings/booking-grid-state';
import { collections } from '@/lib/pocketbase/client';
import { subscribeRealtime } from '@/lib/pocketbase/realtime-subscription';
import { buildRentalTemplate } from '@/lib/utils/rental-template';
import { BookingStatus } from '@/types';

import type ToastService from '@/services/toast';
import type {
  Booking,
  BookingExpanded,
  Customer,
  RentalExpanded,
} from '@/types';
import type Owner from '@ember/owner';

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
  @service declare toast: ToastService;

  grid = new BookingGridState(this);

  constructor(owner: Owner, args: object) {
    super(owner, args);
    void this.grid.refetch();
    subscribeRealtime<Booking>(this, 'booking', {
      onCreated: this.grid.refetch,
      onUpdated: this.grid.refetch,
      onDeleted: this.grid.refetch,
      onResubscribe: this.grid.refetch,
    });
  }

  get isGone() {
    return isDestroying(this) || isDestroyed(this);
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

  handleCustomerSelected = async (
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
      await createBookings(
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
      if (this.isGone) return;

      this.toast.success(
        count > 1 ? `${count} Buchungen erstellt` : 'Buchung erstellt',
      );
      void this.grid.refetch();
    } catch (err) {
      if (!(err instanceof BookingConflictError)) {
        console.error('Error creating booking:', err);
      }
      const message =
        (err instanceof Error ? err.message : null) ||
        'Fehler beim Erstellen der Buchung';
      this.toast.error(message);
    } finally {
      if (!this.isGone) this.pendingBooking = null;
    }
  };

  handleBookingClick = (booking: BookingExpanded, position: Position) => {
    this.selectedBooking = booking;
    this.detailAnchor = position;
    this.detailOpen = true;
  };

  handleConvertToRental = async (booking: BookingExpanded) => {
    this.detailOpen = false;

    // Active or returned booking with linked rental → open that rental
    if (booking.associated_rental) {
      try {
        const rental = await collections
          .rentals()
          .getOne<RentalExpanded>(booking.associated_rental, {
            expand: 'customer,items',
          });
        if (this.isGone) return;
        this.rentalFromBooking = rental;
        this.isRentalSheetOpen = true;
      } catch (err) {
        console.error('Error fetching linked rental:', err);
        if (!this.isGone)
          this.toast.error('Zugehörige Ausleihe nicht gefunden');
      }
      return;
    }

    // Reserved booking → create a new rental pre-filled from booking
    let customer = booking.expand?.customer;
    if (booking.customer) {
      try {
        customer = await collections
          .customers()
          .getOne<Customer>(booking.customer);
      } catch (err) {
        console.error('Error fetching customer:', err);
      }
      if (this.isGone) return;
    }

    this.rentalFromBooking = buildRentalTemplate({
      customer,
      items: booking.expand?.item ? [booking.expand.item] : [],
      expectedOn: booking.end_date,
      remark: booking.notes,
    });
    this.isRentalSheetOpen = true;
  };

  handleRentalSave = () => {
    this.isRentalSheetOpen = false;
    this.rentalFromBooking = null;
    void this.grid.refetch();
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
  handleCreated = () => {
    this.setCreateDialogOpen(false);
    void this.grid.refetch();
  };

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
          @onChanged={{this.grid.refetch}}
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
          @onCreated={{this.handleCreated}}
        />
      </div>
    {{/if}}
  </template>
}

export { BookingsPage };
