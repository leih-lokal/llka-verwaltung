import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { service } from '@ember/service';
import { modifier } from 'ember-modifier';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import {
  Sheet,
  SheetContent,
  SheetFooter,
  SheetHeader,
  SheetTitle,
} from '@/components/ui/sheet';
import { Textarea } from '@/components/ui/textarea';
import {
  CUSTOMER_HIGHLIGHT_MEANINGS,
  ITEM_HIGHLIGHT_MEANINGS,
  describeHighlightColor,
} from '@/lib/constants/colors';
import { DOCUMENTATION } from '@/lib/constants/documentation';
import {
  getItemStatusLabel,
  getRentalStatusLabel,
} from '@/lib/constants/statuses';
import { collections } from '@/lib/pocketbase/client';
import {
  calculateRentalStatus,
  dateToLocalString,
  formatCurrency,
  formatDate,
  formatPhoneNumber,
  formatPhoneNumberForTel,
  toBusinessDay,
} from '@/lib/utils/formatting';
import {
  getCopyCount,
  removeCopyCount,
  setCopyCount,
  type InstanceData,
} from '@/lib/utils/instance-data';
import {
  getMultipleItemAvailability,
  type ItemAvailability,
} from '@/lib/utils/item-availability';
import { buildPartialReturnUpdate } from '@/lib/utils/partial-return-update';
import {
  getReturnedCopyCount,
  type ReturnedItemsData,
} from '@/lib/utils/partial-returns';
import {
  BookingStatus,
  ItemStatus,
  RentalStatus,
  type Customer,
  type Item,
  type Rental,
  type RentalExpanded,
} from '@/types';
import { generateRentalPrintContent } from '@/lib/print/rental-print-content';
import type ToastService from '@/services/toast';
import type UiService from '@/services/ui';
import { CustomerPicker, padIid } from './rental/customer-picker';
import { DateField } from './rental/date-field';
import { FormHelpPanel, HelpCollapsed } from './form-help-panel';
import { ItemPicker } from './rental/item-picker';
import { PartialReturnDialog } from './rental/partial-return-dialog';
import { SelectedItemCard } from './rental/selected-item-card';
import Blocks from '~icons/lucide/blocks';
import Grid2x2Check from '~icons/lucide/grid-2x2-check';
import PrinterIcon from '~icons/lucide/printer';
import SaveIcon from '~icons/lucide/save';
import TrashIcon from '~icons/lucide/trash';
import XIcon from '~icons/lucide/x';

export interface RentalDetailSheetSignature {
  Args: {
    rental: RentalExpanded | null;
    open: boolean;
    onOpenChange: (open: boolean) => void;
    onSave?: (rental: Rental) => void;
    preloadedItems?: Item[];
    sourceReservationId?: string;
    sourceBookingId?: string;
  };
}

interface FormValues {
  /** Number inputs keep their text; '' parses to NaN like valueAsNumber */
  deposit: string;
  deposit_back: string;
  rented_on: string;
  returned_on: string;
  expected_on: string;
  extended_on: string;
  remark: string;
  employee: string;
  employee_back: string;
}

type ErrorField =
  'customer_iid' | 'item_iids' | 'deposit' | 'deposit_back' | 'employee';

const IDENTITY_WARNING =
  'Bitte wählen Sie Ihre Identität in der Navigationsleiste';
// zod's message for an emptied number input
const NOT_A_NUMBER = 'Invalid input: expected number, received NaN';

const STATUS_VARIANTS: Record<
  RentalStatus,
  'default' | 'secondary' | 'destructive'
> = {
  [RentalStatus.Active]: 'default',
  [RentalStatus.Returned]: 'secondary',
  [RentalStatus.PartiallyReturned]: 'default',
  [RentalStatus.Overdue]: 'destructive',
  [RentalStatus.DueToday]: 'secondary',
  [RentalStatus.ReturnedToday]: 'secondary',
};

const today = () => dateToLocalString(new Date());
const inAWeek = () =>
  dateToLocalString(new Date(Date.now() + 7 * 24 * 60 * 60 * 1000));
const toNumber = (text: string) => (text === '' ? NaN : Number(text));
const itemTag = (item: Item) => `${item.name} (#${padIid(item.iid)})`;

// one retry, so a short network failure does not leave the source record open
async function retry<T>(request: () => Promise<T>): Promise<T> {
  try {
    return await request();
  } catch {
    await new Promise((resolve) => setTimeout(resolve, 400));
    return request();
  }
}

const depositOf = (items: Item[], copies: InstanceData) =>
  items.reduce(
    (sum, item) => sum + (item.deposit || 0) * getCopyCount(copies, item.id),
    0,
  );

const dirtyKey = (form: FormValues, customer: Customer | null, items: Item[]) =>
  JSON.stringify([
    {
      ...form,
      deposit: toNumber(form.deposit),
      deposit_back: toNumber(form.deposit_back),
    },
    customer?.iid ?? 0,
    items.map((item) => item.iid),
  ]);

/** Creates, edits, extends and returns (fully or partially) a rental. */
class RentalDetailSheet extends Component<RentalDetailSheetSignature> {
  @service declare ui: UiService;
  @service declare toast: ToastService;

  @tracked isLoading = false;
  @tracked showCancelDialog = false;
  @tracked showDeleteDialog = false;
  @tracked showPartialReturnDialog = false;
  help = new HelpCollapsed();

  // the parent does not pass a new `rental` while the sheet stays open
  @tracked latestRental: Rental | null = null;

  @tracked selectedCustomer: Customer | null = null;
  @tracked selectedItems: Item[] = [];
  @tracked instanceData: InstanceData = {};
  @tracked form: FormValues = this.emptyForm();
  @tracked initialKey = '';
  @tracked submitted = false;
  @tracked itemsValidated = false;

  @tracked itemAvailability = new Map<string, ItemAvailability>();

  preloadedItemsApplied = false;
  // Enter in a field submits the form even while the save button is disabled
  private isSaving = false;
  private availabilityRequest = 0;

  get isGone() {
    return isDestroying(this) || isDestroyed(this);
  }

  emptyForm(): FormValues {
    return {
      deposit: '0',
      deposit_back: '0',
      rented_on: today(),
      returned_on: '',
      expected_on: inAWeek(),
      extended_on: '',
      remark: '',
      employee: '',
      employee_back: '',
    };
  }

  get isNewRental() {
    return !this.args.rental?.id;
  }

  get currentRental(): RentalExpanded | null {
    const { rental } = this.args;
    return rental && this.latestRental?.id === rental.id
      ? { ...rental, ...this.latestRental, expand: rental.expand }
      : rental;
  }

  get isDirty() {
    return (
      dirtyKey(this.form, this.selectedCustomer, this.selectedItems) !==
      this.initialKey
    );
  }

  get rentalStatus() {
    return this.currentRental
      ? calculateRentalStatus(this.currentRental)
      : null;
  }

  get statusVariant() {
    return this.rentalStatus
      ? (STATUS_VARIANTS[this.rentalStatus] ?? 'default')
      : 'default';
  }

  get statusLabel() {
    return this.rentalStatus ? getRentalStatusLabel(this.rentalStatus) : '';
  }

  // takes its inputs as arguments: the load modifier must not depend on them
  async refreshAvailability(items: Item[], excludeRentalId?: string) {
    const request = ++this.availabilityRequest;
    let availability = new Map<string, ItemAvailability>();
    if (items.length > 0) {
      try {
        availability = await getMultipleItemAvailability(
          items.map((item) => item.id),
          excludeRentalId,
        );
      } catch {
        // unknown availability: the cards show total copies, handleSave checks again
      }
    }
    if (request !== this.availabilityRequest || this.isGone) return;
    this.itemAvailability = availability;
  }

  get errors(): Partial<Record<ErrorField, string>> {
    const errors: Partial<Record<ErrorField, string>> = {};
    if (
      (this.submitted || this.itemsValidated) &&
      this.selectedItems.length === 0
    )
      errors.item_iids = 'Mindestens ein Artikel ist erforderlich';
    if (!this.submitted) return errors;

    if (!this.selectedCustomer) errors.customer_iid = 'Nutzer ist erforderlich';
    const deposit = toNumber(this.form.deposit);
    if (isNaN(deposit)) errors.deposit = NOT_A_NUMBER;
    else if (deposit < 0) errors.deposit = 'Kaution muss positiv sein';
    const depositBack = toNumber(this.form.deposit_back);
    if (isNaN(depositBack)) errors.deposit_back = NOT_A_NUMBER;
    else if (depositBack < 0)
      errors.deposit_back = 'Rückkaution muss positiv sein';
    if (this.form.employee.length < 1)
      errors.employee = 'Mitarbeiter (Ausgabe) ist erforderlich';
    return errors;
  }

  get severalItems() {
    return this.selectedItems.length > 1;
  }

  get totalDeposit() {
    return depositOf(this.selectedItems, this.instanceData);
  }

  get remainingDeposit() {
    if (this.isNewRental) return this.totalDeposit;
    return this.selectedItems.reduce(
      (sum, item) =>
        sum +
        (item.deposit || 0) * (this.copies(item) - this.returnedCopies(item)),
      0,
    );
  }

  get hasPartialReturns() {
    return (
      !this.isNewRental &&
      this.totalDeposit !== this.remainingDeposit &&
      this.remainingDeposit > 0
    );
  }

  get canReturn() {
    return !this.isNewRental && !this.form.returned_on;
  }

  get canPrint() {
    return !this.isNewRental && this.selectedCustomer;
  }

  print = () => {
    if (!this.currentRental || !this.selectedCustomer) return;

    const printContent = generateRentalPrintContent({
      rental: this.currentRental,
      customer: this.selectedCustomer,
      items: this.selectedItems,
      instanceData: this.instanceData,
      deposit: toNumber(this.form.deposit),
    });

    const printWindow = window.open('', '_blank');
    if (printWindow) {
      printWindow.document.write(printContent);
      printWindow.document.close();
      printWindow.focus();
      setTimeout(() => {
        printWindow.print();
      }, 250);
    } else {
      this.toast.error(
        'Druckfenster konnte nicht geöffnet werden. Bitte Popup-Blocker überprüfen.',
      );
    }
  };

  copies = (item: Item) => getCopyCount(this.instanceData, item.id);

  returnedCopies = (item: Item) =>
    this.isNewRental
      ? 0
      : getReturnedCopyCount(this.currentRental?.returned_items, item.id);

  availabilityOf = (item: Item) => this.itemAvailability.get(item.id);

  /** Fills the form when the sheet opens or gets another rental. */
  load = modifier(
    (_element: Element, [rental, open]: [RentalExpanded | null, boolean]) => {
      if (!open) {
        this.preloadedItemsApplied = false;
        return;
      }

      let customer: Customer | null = null;
      let items: Item[] = [];
      let instanceData: InstanceData = {};
      const form = this.emptyForm();

      if (rental) {
        this.latestRental = null;
        customer = rental.expand?.customer ?? null;
        if (rental.expand?.items?.length) {
          items = rental.expand.items;
          instanceData = rental.requested_copies || {};
        }
        // date-only fields as the calendar day they stand for
        Object.assign(form, {
          deposit: String(rental.deposit ?? 0),
          deposit_back: String(rental.deposit_back ?? 0),
          rented_on: toBusinessDay(rental.rented_on) || today(),
          returned_on: toBusinessDay(rental.returned_on),
          expected_on: toBusinessDay(rental.expected_on) || inAWeek(),
          extended_on: toBusinessDay(rental.extended_on),
          remark: rental.remark || '',
          employee: rental.employee || '',
          employee_back: rental.employee_back || '',
        });
        this.preloadedItemsApplied = false;
      } else {
        if (this.preloadedItemsApplied) return;
        items = this.args.preloadedItems ?? [];
        for (const item of items) instanceData[item.id] = 1;
        form.deposit = String(
          items.reduce((sum, item) => sum + (item.deposit || 0), 0),
        );
        this.preloadedItemsApplied = true;
      }

      if (!rental?.id) {
        const identity = this.ui.currentIdentity;
        // deferred: adding a toast here would make this modifier depend on the toast queue
        if (!identity)
          setTimeout(() => this.toast.warning(IDENTITY_WARNING), 100);
        else if (form.employee.trim() === '') form.employee = identity;
      }

      this.selectedCustomer = customer;
      this.selectedItems = items;
      this.instanceData = instanceData;
      this.form = form;
      this.initialKey = dirtyKey(form, customer, items);
      this.submitted = false;
      this.itemsValidated = false;
      void this.refreshAvailability(items, rental?.id);
    },
  );

  /** Initial focus and Escape, which the shared sheet does not handle. */
  sheetKeys = modifier((element: HTMLElement) => {
    element.querySelector<HTMLElement>('#customer')?.focus();
    const onKeydown = (event: KeyboardEvent) => {
      if (
        event.key === 'Escape' &&
        !document.querySelector(
          '[data-slot="dialog-content"], [data-slot="popover-content"]',
        )
      )
        this.handleSheetOpenChange(false);
    };
    document.addEventListener('keydown', onKeydown);
    return () => document.removeEventListener('keydown', onKeydown);
  });

  setField = (field: keyof FormValues, event: Event) => {
    const { value } = event.target as HTMLInputElement | HTMLTextAreaElement;
    this.form = { ...this.form, [field]: value };
  };

  setDate = (field: keyof FormValues, value: string) => {
    this.form = { ...this.form, [field]: value };
  };

  setToday = (field: keyof FormValues) => this.setDate(field, today());

  setExpectedOn = (weeks: number) => {
    const date = new Date();
    date.setDate(date.getDate() + weeks * 7);
    this.setDate('expected_on', dateToLocalString(date));
  };

  async showCustomerNotifications(customer: Customer) {
    try {
      const activeRentals = await collections
        .rentals()
        .getList<RentalExpanded>(1, 10, {
          filter: `customer='${customer.id}' && returned_on=''`,
          expand: 'items',
        });
      if (this.isGone) return;

      const itemNames = activeRentals.items
        .flatMap(
          (rental) => rental.expand?.items?.map((item) => item.name) || [],
        )
        .filter(Boolean);

      if (itemNames.length > 0 && itemNames.length < 3) {
        this.toast.warning(
          `Nutzer:in hat schon diese Gegenstände ausgeliehen: ${itemNames.join(', ')}`,
          { timeout: 6000 },
        );
      } else if (itemNames.length >= 3) {
        this.toast.error(
          `Nutzer:in hat schon mehr als 2 Gegenstände ausgeliehen: ${itemNames.join(', ')}`,
          { timeout: 6000 },
        );
      }

      if (customer.remark && customer.remark.trim() !== '') {
        this.toast.error(customer.remark, { sticky: true });
      }

      if (customer.highlight_color) {
        const description = describeHighlightColor(
          customer.highlight_color,
          CUSTOMER_HIGHLIGHT_MEANINGS,
        );
        this.toast.info(
          `Diese/r Nutzer:in wurde farblich markiert: ${description}`,
          { sticky: true },
        );
      }
    } catch (err) {
      console.error('Error checking customer:', err);
    }
  }

  showItemNotifications(item: Item) {
    if (
      item.status !== ItemStatus.InStock &&
      item.status !== ItemStatus.Reserved
    ) {
      this.toast.error(
        `${itemTag(item)} ist nicht verfügbar, hat Status: ${getItemStatusLabel(item.status)}`,
        { timeout: 10000 },
      );
    }

    if (item.highlight_color) {
      const description = describeHighlightColor(
        item.highlight_color,
        ITEM_HIGHLIGHT_MEANINGS,
      );
      this.toast.info(
        `${itemTag(item)} wurde farblich markiert: ${description}`,
        { sticky: true },
      );
    }
  }

  handleCustomerSelect = (customer: Customer) => {
    this.selectedCustomer = customer;
    void this.showCustomerNotifications(customer);
  };

  setItems(items: Item[], instanceData: InstanceData) {
    this.selectedItems = items;
    this.instanceData = instanceData;
    this.itemsValidated = true;
    this.form = {
      ...this.form,
      deposit: String(depositOf(items, instanceData)),
    };
    void this.refreshAvailability(items, this.args.rental?.id);
  }

  handleItemSelect = (item: Item) => {
    if (this.selectedItems.some((each) => each.id === item.id)) {
      this.toast.warning('Dieser Gegenstand wurde bereits hinzugefügt');
      return;
    }
    this.setItems(
      [...this.selectedItems, item],
      setCopyCount(this.instanceData, item.id, 1),
    );
    this.showItemNotifications(item);
  };

  handleItemRemove = (itemId: string) => {
    this.setItems(
      this.selectedItems.filter((item) => item.id !== itemId),
      removeCopyCount(this.instanceData, itemId),
    );
  };

  handleCopyCountChange = (itemId: string, newCount: number) => {
    const availability = this.itemAvailability.get(itemId);
    if (availability && newCount > availability.availableCopies) {
      this.toast.error(
        `Nur ${availability.availableCopies} von ${availability.totalCopies} Exemplaren verfügbar`,
      );
      return;
    }
    this.instanceData = setCopyCount(this.instanceData, itemId, newCount);
    this.form = {
      ...this.form,
      deposit: String(depositOf(this.selectedItems, this.instanceData)),
    };
  };

  submit = (event: Event) => {
    event.preventDefault();
    void this.handleSave();
  };

  handleSave = async () => {
    this.submitted = true;
    const { errors } = this;
    if (Object.keys(errors).length > 0) {
      const firstInput = (
        ['deposit', 'deposit_back', 'employee'] as const
      ).find((field) => errors[field]);
      if (firstInput) document.getElementById(firstInput)?.focus();
      return;
    }

    if (this.isSaving) return;
    this.isSaving = true;
    this.isLoading = true;
    try {
      const { rental } = this.args;
      const { isNewRental, instanceData } = this;
      const data = this.form;
      const { sourceReservationId, sourceBookingId } = this.args;

      const customer = await collections
        .customers()
        .getFirstListItem<Customer>(`iid=${this.selectedCustomer?.iid ?? 0}`);
      const items = await Promise.all(
        this.selectedItems.map((selected) =>
          collections.items().getFirstListItem<Item>(`iid=${selected.iid}`),
        ),
      );

      // A new rental puts out every item, an edit only what it adds on top of
      // the stored rental; skipped when returning.
      if (!data.returned_on) {
        const heldItemIds =
          isNewRental || rental?.returned_on ? [] : (rental?.items ?? []);
        const heldCopies = (itemId: string) =>
          heldItemIds.includes(itemId)
            ? getCopyCount(rental?.requested_copies, itemId)
            : 0;

        const unavailableItems = items.filter(
          (item) =>
            !heldItemIds.includes(item.id) &&
            item.status !== ItemStatus.InStock &&
            item.status !== ItemStatus.Reserved,
        );
        if (unavailableItems.length > 0) {
          this.toast.error(
            `Folgende Gegenstände sind nicht verfügbar: ${unavailableItems.map(itemTag).join(', ')}`,
          );
          return;
        }

        const increasedItems = items.filter(
          (item) => getCopyCount(instanceData, item.id) > heldCopies(item.id),
        );
        if (increasedItems.length > 0) {
          let freshAvailability: Map<string, ItemAvailability>;
          try {
            freshAvailability = await getMultipleItemAvailability(
              increasedItems.map((item) => item.id),
              rental?.id,
            );
          } catch {
            // fail closed
            this.toast.error(
              'Verfügbarkeit konnte nicht geprüft werden — bitte erneut versuchen',
            );
            return;
          }

          for (const item of increasedItems) {
            const availability = freshAvailability.get(item.id);
            if (
              !availability ||
              getCopyCount(instanceData, item.id) > availability.availableCopies
            ) {
              this.toast.error(
                `${itemTag(item)}: Nur ${availability?.availableCopies ?? 0} von ${availability?.totalCopies ?? 0} Exemplaren verfügbar`,
              );
              return;
            }
          }
        }
      }

      // cleared optional fields are sent as '': PATCH only updates fields in the body
      const formData: Partial<Rental> = {
        customer: customer.id,
        items: items.map((item) => item.id),
        requested_copies: instanceData,
        deposit: toNumber(data.deposit),
        deposit_back: toNumber(data.deposit_back),
        rented_on: data.rented_on,
        returned_on: data.returned_on,
        expected_on: data.expected_on,
        extended_on: data.extended_on,
        remark: data.remark,
        employee: data.employee,
        employee_back: data.employee_back,
      };

      let savedRental: Rental;
      if (isNewRental) {
        savedRental = await collections.rentals().create<Rental>(formData);
        this.toast.success('Leihvorgang erfolgreich erstellt');

        if (sourceReservationId) {
          try {
            await retry(() =>
              collections
                .reservations()
                .update(sourceReservationId, { done: true }),
            );
          } catch (err) {
            console.error('Error marking reservation as complete:', err);
            this.toast.warning(
              'Leihvorgang erstellt, aber Reservierung konnte nicht aktualisiert werden — bitte manuell schließen',
            );
          }
        }

        if (sourceBookingId) {
          try {
            await retry(() =>
              collections.bookings().update(sourceBookingId, {
                status: BookingStatus.Active,
                associated_rental: savedRental.id,
              }),
            );
          } catch (err) {
            console.error('Error marking booking as active:', err);
            this.toast.warning(
              'Leihvorgang erstellt, aber Buchung konnte nicht aktualisiert werden — bitte manuell schließen',
            );
          }
        }
      } else if (rental) {
        savedRental = await collections
          .rentals()
          .update<Rental>(rental.id, formData);
        this.toast.success('Leihvorgang erfolgreich aktualisiert');

        if (formData.returned_on) {
          try {
            const linked = await collections
              .bookings()
              .getFullList<{ id: string }>({
                filter: `associated_rental="${rental.id}"`,
              });
            await Promise.all(
              linked.map((booking) =>
                collections
                  .bookings()
                  .update(booking.id, { status: BookingStatus.Returned }),
              ),
            );
          } catch {
            // a rental without a booking is the usual case
          }
        }
      } else {
        return;
      }

      if (this.isGone) return;
      this.args.onSave?.(savedRental);
      this.args.onOpenChange(false);
    } catch (err) {
      console.error('Error saving rental:', err);
      // the server's own text (a hook's reason, in English) where there is one
      const response = (err as { response?: { message?: unknown } } | null)
        ?.response;
      this.toast.error(
        err instanceof Error && err.message
          ? err.message
          : typeof response?.message === 'string'
            ? response.message
            : 'Fehler beim Speichern des Leihvorgangs',
      );
    } finally {
      this.isSaving = false;
      if (!this.isGone) this.isLoading = false;
    }
  };

  handleDelete = async () => {
    const { rental } = this.args;
    if (!rental?.id) return;

    this.isLoading = true;
    try {
      await collections.rentals().delete(rental.id);
      this.toast.success('Leihvorgang erfolgreich gelöscht');
      if (this.isGone) return;
      this.showDeleteDialog = false;
      this.args.onSave?.(rental);
      this.args.onOpenChange(false);
    } catch (err) {
      console.error('Error deleting rental:', err);
      this.toast.error('Fehler beim Löschen des Leihvorgangs');
    } finally {
      if (!this.isGone) this.isLoading = false;
    }
  };

  handleReturn = async () => {
    const { rental } = this.args;
    if (this.isNewRental || !rental) return;

    const data = this.form;
    const next = { ...data };
    const identity = this.ui.currentIdentity;

    if (!data.returned_on) next.returned_on = today();
    if (toNumber(data.deposit_back) === 0 && toNumber(data.deposit) > 0)
      next.deposit_back = data.deposit;
    if (data.employee_back.trim() === '') {
      if (identity) next.employee_back = identity;
      else this.toast.warning(IDENTITY_WARNING);
    }
    this.form = next;

    // after partial returns: mark every remaining copy as returned
    const returnedItems = this.currentRental?.returned_items;
    if (returnedItems && Object.keys(returnedItems).length > 0) {
      this.isLoading = true;
      try {
        const completeReturnedItems: ReturnedItemsData = {};
        for (const itemId of rental.items) {
          completeReturnedItems[itemId] = getCopyCount(
            rental.requested_copies,
            itemId,
          );
        }

        const updatedRental = await collections
          .rentals()
          .update<Rental>(rental.id, {
            returned_items: completeReturnedItems,
            returned_on: today(),
            deposit_back: toNumber(data.deposit),
            employee_back: identity || data.employee_back,
          });

        this.toast.success('Alle Gegenstände zurückgegeben');
        if (this.isGone) return;
        this.args.onSave?.(updatedRental);
        this.args.onOpenChange(false);
      } catch (err) {
        console.error('Error completing return:', err);
        this.toast.error('Fehler beim Zurückgeben');
      } finally {
        if (!this.isGone) this.isLoading = false;
      }
      return;
    }

    await this.handleSave();
  };

  handlePartialReturn = async (
    itemsToReturn: ReturnedItemsData,
    depositBack: number,
  ) => {
    const { rental } = this.args;
    if (!rental || this.isNewRental) return false;

    this.isLoading = true;
    try {
      // merge into the stored rental, not the `rental` argument from when the sheet opened
      const latest = await collections.rentals().getOne<Rental>(rental.id);
      if (this.isGone) return false;
      if (latest.returned_on) {
        this.toast.error(
          'Dieser Leihvorgang wurde inzwischen vollständig zurückgegeben',
        );
        this.showPartialReturnDialog = false;
        this.args.onSave?.(latest);
        this.args.onOpenChange(false);
        return false;
      }

      const update = buildPartialReturnUpdate(
        latest,
        itemsToReturn,
        depositBack,
      );
      const updateData: Partial<Rental> = {
        returned_items: update.returned_items,
        deposit_back: update.deposit_back,
        employee_back: this.ui.currentIdentity || latest.employee_back,
      };
      if (update.isFullyReturned) updateData.returned_on = today();

      const updatedRental = await collections
        .rentals()
        .update<Rental>(rental.id, updateData);

      this.toast.success(
        update.isFullyReturned
          ? 'Alle Gegenstände zurückgegeben'
          : 'Teilrückgabe erfolgreich',
      );
      if (this.isGone) return true;
      this.showPartialReturnDialog = false;
      this.args.onSave?.(updatedRental);

      if (update.isFullyReturned) {
        this.args.onOpenChange(false);
      } else {
        // the sheet stays open: the next partial return and a later save build on the stored state
        const wasDirty = this.isDirty;
        this.latestRental = updatedRental;
        this.form = {
          ...this.form,
          deposit_back: String(updatedRental.deposit_back ?? 0),
          employee_back: updatedRental.employee_back || '',
        };
        if (!wasDirty)
          this.initialKey = dirtyKey(
            this.form,
            this.selectedCustomer,
            this.selectedItems,
          );
      }
      return true;
    } catch (err) {
      console.error('Error processing partial return:', err);
      this.toast.error('Fehler bei der Teilrückgabe');
      return false;
    } finally {
      if (!this.isGone) this.isLoading = false;
    }
  };

  handleSheetOpenChange = (open: boolean) => {
    if (!open && this.isDirty) this.showCancelDialog = true;
    else this.args.onOpenChange(open);
  };

  handleCancel = () => this.handleSheetOpenChange(false);

  handleConfirmCancel = () => {
    this.showCancelDialog = false;
    this.args.onOpenChange(false);
  };

  setShowCancelDialog = (open: boolean) => (this.showCancelDialog = open);
  setShowDeleteDialog = (open: boolean) => (this.showDeleteDialog = open);
  setShowPartialReturnDialog = (open: boolean) =>
    (this.showPartialReturnDialog = open);

  <template>
    <span hidden {{this.load @rental @open}}></span>

    <Sheet @open={{@open}} @onOpenChange={{this.handleSheetOpenChange}}>
      {{! the shared sheet adds a close button the React sheet does not have }}
      <SheetContent
        @class="group/sheet w-full sm:max-w-4xl flex flex-col overflow-hidden [&>button:last-child]:hidden"
        {{this.sheetKeys}}
      >
        <SheetHeader @class="border-b pb-6 mb-6 px-6 shrink-0">
          <div class="flex items-start justify-between gap-4">
            <div class="flex-1 min-w-0">
              <div class="mb-2">
                <SheetTitle @class="text-2xl">
                  {{if
                    this.isNewRental
                    "Neuer Leihvorgang"
                    "Leihvorgang bearbeiten"
                  }}
                </SheetTitle>
              </div>
              {{#unless this.isNewRental}}
                {{#if @rental}}
                  <div class="flex gap-2 text-sm text-muted-foreground">
                    <span>Ausgeliehen: {{formatDate @rental.rented_on}}</span>
                    <span>•</span>
                    <span>Erwartet: {{formatDate @rental.expected_on}}</span>
                  </div>
                  <div class="mt-2">
                    <span class="text-xs font-mono text-muted-foreground/70">
                      ID:
                      {{@rental.id}}
                    </span>
                  </div>
                {{/if}}
              {{/unless}}
            </div>
            {{#if this.rentalStatus}}
              <div class="shrink-0">
                <Badge
                  @variant={{this.statusVariant}}
                >{{this.statusLabel}}</Badge>
              </div>
            {{/if}}
          </div>
        </SheetHeader>

        <form
          class="space-y-8 px-6 overflow-y-auto flex-1"
          {{on "submit" this.submit}}
        >
          <section class="space-y-4">
            <div class="border-b pb-2 mb-4">
              <h3 class="font-semibold text-lg">Nutzer:in & Gegenstände</h3>
            </div>
            <div class="grid grid-cols-2 gap-4">
              <div class="space-y-4">
                <div>
                  <Label @for="customer">Nutzer:in auswählen *</Label>
                  <CustomerPicker
                    @selected={{this.selectedCustomer}}
                    @onSelect={{this.handleCustomerSelect}}
                    @invalid={{if this.errors.customer_iid true false}}
                    @errorId="rental-customer_iid-error"
                  />
                  {{#if this.errors.customer_iid}}
                    <p
                      id="rental-customer_iid-error"
                      class="text-sm text-destructive mt-1"
                    >
                      {{this.errors.customer_iid}}
                    </p>
                  {{/if}}
                </div>

                {{#let this.selectedCustomer as |customer|}}
                  {{#if customer}}
                    <div class="border rounded-lg p-4 bg-muted/50">
                      <div class="flex items-start justify-between">
                        <div class="flex-1">
                          <div class="flex items-baseline gap-2 mb-1">
                            <span
                              class="font-mono text-primary font-semibold text-lg"
                            >
                              #{{padIid customer.iid}}
                            </span>
                            <span class="font-semibold text-lg">
                              {{customer.firstname}}
                              {{customer.lastname}}
                            </span>
                          </div>
                          <div class="space-y-1 text-sm text-muted-foreground">
                            {{#if customer.email}}<p
                              >{{customer.email}}</p>{{/if}}
                            {{#if customer.phone}}
                              <p>
                                <a
                                  href="tel:{{formatPhoneNumberForTel
                                    customer.phone
                                  }}"
                                  class="hover:underline font-mono text-base text-foreground"
                                  title="Zum Anrufen klicken"
                                >
                                  {{formatPhoneNumber customer.phone}}
                                </a>
                              </p>
                            {{/if}}
                            {{#if customer.street}}
                              <p>{{customer.street}},
                                {{customer.postal_code}}
                                {{customer.city}}</p>
                            {{/if}}
                          </div>
                        </div>
                      </div>
                    </div>
                  {{/if}}
                {{/let}}
              </div>

              <div class="space-y-4">
                <div>
                  <Label @for="item">Gegenstände auswählen *</Label>
                  <ItemPicker
                    @selected={{this.selectedItems}}
                    @onSelect={{this.handleItemSelect}}
                    @invalid={{if this.errors.item_iids true false}}
                    @errorId="rental-item_iids-error"
                  />
                  {{#if this.errors.item_iids}}
                    <p
                      id="rental-item_iids-error"
                      class="text-sm text-destructive mt-1"
                    >
                      {{this.errors.item_iids}}
                    </p>
                  {{/if}}
                </div>

                {{#if this.selectedItems.length}}
                  <div class="space-y-2">
                    {{#each this.selectedItems key="id" as |item|}}
                      <SelectedItemCard
                        @item={{item}}
                        @copyCount={{this.copies item}}
                        @returnedCount={{this.returnedCopies item}}
                        @availability={{this.availabilityOf item}}
                        @onRemove={{this.handleItemRemove}}
                        @onCopyCountChange={{this.handleCopyCountChange}}
                      />
                    {{/each}}
                    {{#if this.severalItems}}
                      <div class="pt-3 border-t-2 border-primary">
                        <div
                          class="flex items-center justify-between bg-primary/10 rounded-lg p-4"
                        >
                          <span class="text-lg font-semibold text-primary">
                            {{#if this.hasPartialReturns}}
                              <span class="line-through opacity-60 mr-2">
                                {{formatCurrency this.totalDeposit}}
                              </span>
                              Verbleibendes Pfand:
                            {{else}}
                              Gesamt Pfand:
                            {{/if}}
                          </span>
                          <span class="text-3xl font-bold text-primary">
                            {{formatCurrency
                              (if
                                this.hasPartialReturns
                                this.remainingDeposit
                                this.totalDeposit
                              )
                            }}
                          </span>
                        </div>
                      </div>
                    {{/if}}
                  </div>
                {{/if}}
              </div>
            </div>
          </section>

          <section class="space-y-4">
            <div class="border-b pb-2 mb-4">
              <h3 class="font-semibold text-lg">Zeitraum</h3>
            </div>
            <div class="grid grid-cols-2 gap-4">
              <div>
                <Label @for="rented_on">Ausgeliehen am *</Label>
                <div class="flex gap-2 mt-1">
                  <DateField
                    @id="rented_on"
                    @value={{this.form.rented_on}}
                    @onChange={{fn this.setDate "rented_on"}}
                  />
                  <Button
                    @type="button"
                    @variant="outline"
                    @size="sm"
                    @class="shrink-0"
                    title="Heute"
                    {{on "click" (fn this.setToday "rented_on")}}
                  >
                    Heute
                  </Button>
                </div>
              </div>

              <div>
                <Label @for="expected_on">Zurückerwartet am *</Label>
                <div class="flex gap-2 mt-1">
                  <DateField
                    @id="expected_on"
                    @value={{this.form.expected_on}}
                    @onChange={{fn this.setDate "expected_on"}}
                  />
                  <div class="flex gap-1 shrink-0">
                    <Button
                      @type="button"
                      @variant="outline"
                      @size="sm"
                      title="1 Woche"
                      {{on "click" (fn this.setExpectedOn 1)}}
                    >
                      1W
                    </Button>
                    <Button
                      @type="button"
                      @variant="outline"
                      @size="sm"
                      title="2 Wochen"
                      {{on "click" (fn this.setExpectedOn 2)}}
                    >
                      2W
                    </Button>
                    <Button
                      @type="button"
                      @variant="outline"
                      @size="sm"
                      title="3 Wochen"
                      {{on "click" (fn this.setExpectedOn 3)}}
                    >
                      3W
                    </Button>
                  </div>
                </div>
              </div>

              {{#unless this.isNewRental}}
                <div>
                  <Label @for="extended_on">Verlängert am</Label>
                  <div class="flex gap-2 mt-1">
                    <DateField
                      @id="extended_on"
                      @value={{this.form.extended_on}}
                      @onChange={{fn this.setDate "extended_on"}}
                    />
                    <Button
                      @type="button"
                      @variant="outline"
                      @size="sm"
                      @class="shrink-0"
                      title="Heute"
                      {{on "click" (fn this.setToday "extended_on")}}
                    >
                      Heute
                    </Button>
                  </div>
                </div>

                <div>
                  <Label @for="returned_on">Zurückgegeben am</Label>
                  <div class="flex gap-2 mt-1">
                    <DateField
                      @id="returned_on"
                      @value={{this.form.returned_on}}
                      @onChange={{fn this.setDate "returned_on"}}
                    />
                    <Button
                      @type="button"
                      @variant="outline"
                      @size="sm"
                      @class="shrink-0"
                      title="Heute zurückgegeben"
                      {{on "click" (fn this.setToday "returned_on")}}
                    >
                      Heute
                    </Button>
                  </div>
                </div>
              {{/unless}}
            </div>
          </section>

          <section class="space-y-4">
            <div class="border-b pb-2 mb-4">
              <h3 class="font-semibold text-lg">Pfand</h3>
            </div>
            <div class="grid grid-cols-2 gap-4">
              <div>
                <Label @for="deposit">Pfand gegeben (€) *</Label>
                <Input
                  id="deposit"
                  @type="number"
                  step="0.01"
                  value={{this.form.deposit}}
                  aria-invalid={{if this.errors.deposit "true"}}
                  aria-describedby={{if
                    this.errors.deposit
                    "rental-deposit-error"
                  }}
                  @class="mt-1"
                  {{on "input" (fn this.setField "deposit")}}
                />
                {{#if this.errors.deposit}}
                  <p
                    id="rental-deposit-error"
                    class="text-sm text-destructive mt-1"
                  >
                    {{this.errors.deposit}}
                  </p>
                {{/if}}
              </div>

              {{#unless this.isNewRental}}
                <div>
                  <Label @for="deposit_back">Pfand zurückgegeben (€) *</Label>
                  <Input
                    id="deposit_back"
                    @type="number"
                    step="0.01"
                    value={{this.form.deposit_back}}
                    aria-invalid={{if this.errors.deposit_back "true"}}
                    aria-describedby={{if
                      this.errors.deposit_back
                      "rental-deposit_back-error"
                    }}
                    @class="mt-1"
                    {{on "input" (fn this.setField "deposit_back")}}
                  />
                  {{#if this.errors.deposit_back}}
                    <p
                      id="rental-deposit_back-error"
                      class="text-sm text-destructive mt-1"
                    >
                      {{this.errors.deposit_back}}
                    </p>
                  {{/if}}
                </div>
              {{/unless}}
            </div>
          </section>

          <section class="space-y-4">
            <div class="border-b pb-2 mb-4">
              <h3 class="font-semibold text-lg">Mitarbeiter</h3>
            </div>
            <div class="grid grid-cols-2 gap-4">
              <div>
                <Label @for="employee">Ausgabe *</Label>
                <Input
                  id="employee"
                  value={{this.form.employee}}
                  aria-invalid={{if this.errors.employee "true"}}
                  aria-describedby={{if
                    this.errors.employee
                    "rental-employee-error"
                  }}
                  @class="mt-1"
                  {{on "input" (fn this.setField "employee")}}
                />
                {{#if this.errors.employee}}
                  <p
                    id="rental-employee-error"
                    class="text-sm text-destructive mt-1"
                  >
                    {{this.errors.employee}}
                  </p>
                {{/if}}
              </div>

              {{#unless this.isNewRental}}
                <div>
                  <Label @for="employee_back">Rücknahme</Label>
                  <Input
                    id="employee_back"
                    value={{this.form.employee_back}}
                    @class="mt-1"
                    {{on "input" (fn this.setField "employee_back")}}
                  />
                </div>
              {{/unless}}

              <div class="col-span-2">
                <Label @for="remark">Bemerkung</Label>
                <Textarea
                  id="remark"
                  value={{this.form.remark}}
                  @class="mt-1"
                  rows="3"
                  {{on "input" (fn this.setField "remark")}}
                />
              </div>
            </div>
          </section>
        </form>

        <SheetFooter @class="border-t pt-6 pb-6 px-6 shrink-0 bg-background">
          <div class="flex justify-between w-full gap-4">
            <div class="flex gap-2">
              <Button
                @type="button"
                @variant="outline"
                @disabled={{this.isLoading}}
                @size="lg"
                @class="w-10 h-10 p-0"
                title="Abbrechen"
                aria-label="Abbrechen"
                {{on "click" this.handleCancel}}
              >
                <XIcon class="size-5" />
              </Button>
              {{#unless this.isNewRental}}
                <Button
                  @type="button"
                  @variant="destructive"
                  @disabled={{this.isLoading}}
                  @size="lg"
                  @class="w-10 h-10 p-0"
                  title="Löschen"
                  aria-label="Löschen"
                  {{on "click" (fn this.setShowDeleteDialog true)}}
                >
                  <TrashIcon class="size-5" />
                </Button>
              {{/unless}}
              {{#if this.canPrint}}
                <Button
                  @type="button"
                  @variant="outline"
                  @disabled={{this.isLoading}}
                  @size="lg"
                  @class="w-10 h-10 p-0"
                  title="Drucken"
                  aria-label="Drucken"
                  {{on "click" this.print}}
                >
                  <PrinterIcon class="size-5" />
                </Button>
              {{/if}}
            </div>
            <div class="flex gap-3">
              {{#if this.canReturn}}
                <Button
                  @type="button"
                  @variant="outline"
                  @class="min-w-[140px] border-green-700 text-green-700 hover:bg-green-50 dark:border-green-400 dark:text-green-400 dark:hover:bg-green-950/30"
                  @disabled={{this.isLoading}}
                  @size="lg"
                  {{on "click" (fn this.setShowPartialReturnDialog true)}}
                >
                  <Blocks class="size-5 mr-2" />
                  Teilrückgabe
                </Button>
                <Button
                  @type="button"
                  @variant="default"
                  @class="bg-green-700 hover:bg-green-800 text-white min-w-[140px]"
                  @disabled={{this.isLoading}}
                  @size="lg"
                  {{on "click" this.handleReturn}}
                >
                  <Grid2x2Check class="size-5 mr-2" />
                  Alles zurückgeben
                </Button>
              {{/if}}
              <Button
                @type="submit"
                @disabled={{this.isLoading}}
                @size="lg"
                @class="min-w-[120px]"
                {{on "click" this.submit}}
              >
                <SaveIcon class="size-5 mr-2" />
                {{if this.isLoading "Speichern..." "Speichern"}}
              </Button>
            </div>
          </div>
        </SheetFooter>

        <div
          data-slot="sheet-overlay-content"
          class="pointer-events-none fixed inset-0 animate-in fade-in-0 delay-500 fill-mode-backwards group-data-[state=closed]/sheet:hidden [&>*]:pointer-events-auto"
        >
          <FormHelpPanel
            @content={{DOCUMENTATION.rentalForm}}
            @isCollapsed={{this.help.isCollapsed}}
            @onToggle={{this.help.toggle}}
          />
        </div>
      </SheetContent>
    </Sheet>

    <Dialog
      @open={{this.showCancelDialog}}
      @onOpenChange={{this.setShowCancelDialog}}
    >
      <DialogContent>
        <DialogHeader>
          <DialogTitle>Änderungen verwerfen?</DialogTitle>
          <DialogDescription>
            Sie haben ungespeicherte Änderungen. Möchten Sie diese wirklich
            verwerfen?
          </DialogDescription>
        </DialogHeader>
        <DialogFooter>
          <Button
            @variant="outline"
            {{on "click" (fn this.setShowCancelDialog false)}}
          >
            Zurück
          </Button>
          <Button
            @variant="destructive"
            {{on "click" this.handleConfirmCancel}}
          >
            Verwerfen
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>

    <Dialog
      @open={{this.showDeleteDialog}}
      @onOpenChange={{this.setShowDeleteDialog}}
    >
      <DialogContent>
        <DialogHeader>
          <DialogTitle>Leihvorgang löschen?</DialogTitle>
          <DialogDescription>
            Möchten Sie diesen Leihvorgang wirklich löschen? Diese Aktion kann
            nicht rückgängig gemacht werden.
          </DialogDescription>
        </DialogHeader>
        <DialogFooter>
          <Button
            @variant="outline"
            {{on "click" (fn this.setShowDeleteDialog false)}}
          >
            Abbrechen
          </Button>
          <Button
            @variant="destructive"
            @disabled={{this.isLoading}}
            {{on "click" this.handleDelete}}
          >
            Löschen
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>

    <PartialReturnDialog
      @open={{this.showPartialReturnDialog}}
      @onOpenChange={{this.setShowPartialReturnDialog}}
      @items={{this.selectedItems}}
      @instanceData={{this.instanceData}}
      @returnedItems={{this.currentRental.returned_items}}
      @isLoading={{this.isLoading}}
      @onConfirm={{this.handlePartialReturn}}
    />
  </template>
}

export { RentalDetailSheet };
