/**
 * Customer Detail Sheet Component
 * Displays and edits customer information with rental/reservation history
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import type { TOC } from '@ember/component/template-only';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { array, concat, fn } from '@ember/helper';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import { service } from '@ember/service';
import { eq } from 'ember-truth-helpers';
import { t } from 'ember-intl';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Calendar } from '@/components/ui/calendar';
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
import { RadioGroup, RadioGroupItem } from '@/components/ui/radio-group';
import {
  Popover,
  PopoverContent,
  PopoverTrigger,
} from '@/components/ui/popover';
import {
  Sheet,
  SheetContent,
  SheetFooter,
  SheetHeader,
  SheetTitle,
} from '@/components/ui/sheet';
import { Textarea } from '@/components/ui/textarea';
import {
  HIGHLIGHT_COLOR_CLASSES,
  getHighlightColorClasses,
} from '@/lib/constants/colors';
import { DOCUMENTATION } from '@/lib/constants/documentation';
import { getRentalStatusLabel } from '@/lib/constants/statuses';
import { collections, pb } from '@/lib/pocketbase/client';
import {
  calculateRentalStatus,
  dateToLocalString,
  formatDate,
  formatPhoneNumber,
  formatPhoneNumberForTel,
  isValidPhoneNumber,
  toBusinessDay,
} from '@/lib/utils/formatting';
import { fetchNextIid } from '@/lib/utils/next-iid';
import { currentLocale, translate } from '@/lib/i18n';
import { generateCustomerPrintContent } from '@/lib/print/customer-print-content';
import type ToastService from '@/services/toast';
import {
  HighlightColor,
  RentalStatus,
  type Customer,
  type Item,
  type RentalExpanded,
  type ReservationExpanded,
} from '@/types';
import { FormHelpPanel, HelpCollapsed } from './form-help-panel';
import {
  HighlightColorPicker,
  type HighlightColorValue,
} from './highlight-color-picker';
import CalendarIcon from '~icons/lucide/calendar';
import Heart from '~icons/lucide/heart';
import MailIcon from '~icons/lucide/mail';
import MapPinIcon from '~icons/lucide/map-pin';
import PaletteIcon from '~icons/lucide/palette';
import PencilIcon from '~icons/lucide/pencil';
import PhoneIcon from '~icons/lucide/phone';
import PrinterIcon from '~icons/lucide/printer';
import SaveIcon from '~icons/lucide/save';
import Trash2Icon from '~icons/lucide/trash';
import UserIcon from '~icons/lucide/user';
import XIcon from '~icons/lucide/x';

export interface CustomerDetailSheetSignature {
  Args: {
    /** null or a record without id (prefill data) creates a new customer */
    customer: Customer | null;
    open: boolean;
    onOpenChange: (open: boolean) => void;
    onSave?: (customer: Customer) => void;
  };
}

interface FormValues {
  /** Text of the number input */
  iid: string;
  firstname: string;
  lastname: string;
  email: string;
  phone: string;
  street: string;
  postal_code: string;
  city: string;
  registered_on: string;
  renewed_on: string;
  /** null = not chosen yet (new customers): staff must pick Ja or Nein */
  newsletter: boolean | null;
  remark: string;
  highlight_color: HighlightColorValue;
}

type TextFieldName = Exclude<
  keyof FormValues,
  'newsletter' | 'highlight_color'
>;
type FormErrors = Partial<Record<keyof FormValues, string>>;

// Same pattern as zod 4's z.string().email(), which the React form uses
const EMAIL_PATTERN =
  /^(?!\.)(?!.*\.\.)([A-Za-z0-9_'+\-.]*)[A-Za-z0-9_+-]@([A-Za-z0-9][A-Za-z0-9-]*\.)+[A-Za-z]{2,}$/;

/** Validation of the React form's zod schema, with its messages */
function validate(values: FormValues): FormErrors {
  const errors: FormErrors = {};
  const iid = values.iid.trim() === '' ? NaN : Number(values.iid);
  if (Number.isNaN(iid)) {
    errors.iid = translate('customers.validation.iid-required');
  } else if (!Number.isInteger(iid)) {
    // zod's own message for .int(), as the React form shows it
    errors.iid = translate('customers.validation.iid-integer');
  } else if (iid < 1) {
    errors.iid = translate('customers.validation.iid-min');
  }
  if (!values.firstname)
    errors.firstname = translate('customers.validation.firstname-required');
  if (!values.lastname)
    errors.lastname = translate('customers.validation.lastname-required');
  if (values.email && !EMAIL_PATTERN.test(values.email)) {
    errors.email = translate('customers.validation.email-invalid');
  }
  if (!isValidPhoneNumber(values.phone)) {
    errors.phone = translate('customers.validation.phone-invalid');
  }
  if (values.newsletter === null) {
    errors.newsletter = translate('customers.validation.newsletter-required');
  }
  return errors;
}

function longDate(value: string) {
  return value
    ? new Date(value).toLocaleDateString(currentLocale(), {
        day: '2-digit',
        month: 'long',
        year: 'numeric',
      })
    : '';
}

function toDate(value: string) {
  return value ? new Date(value) : undefined;
}

function paddedIid(iid: number | undefined) {
  return String(iid).padStart(4, '0');
}

function iidHead(item: Item) {
  return paddedIid(item.iid).substring(0, 2);
}

function iidTail(item: Item) {
  return paddedIid(item.iid).substring(2, 4);
}

function additionalCount(items: Item[]) {
  return items.length - 1;
}

function mapsUrl(customer: Customer) {
  return `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(
    [customer.street, customer.postal_code, customer.city]
      .filter(Boolean)
      .join(', '),
  )}`;
}

const CALENDAR_START = new Date(2020, 0);
const CALENDAR_END = new Date(2030, 11);

interface TextFieldSignature {
  Element: HTMLDivElement;
  Args: {
    id: string;
    label: string;
    value: string;
    type?: string;
    error?: string;
    onInput: (event: Event) => void;
  };
}

const TextField: TOC<TextFieldSignature> = <template>
  <div ...attributes>
    <Label @for={{@id}}>{{@label}}</Label>
    <Input
      id={{@id}}
      @type={{@type}}
      @class="mt-1.5"
      value={{@value}}
      aria-invalid={{if @error "true"}}
      aria-describedby={{if @error (concat "customer-" @id "-error")}}
      {{on "input" @onInput}}
    />
    {{#if @error}}
      <p
        id={{concat "customer-" @id "-error"}}
        class="text-sm text-destructive mt-1"
      >
        {{@error}}
      </p>
    {{/if}}
  </div>
</template>;

/** First item of a history row as an ID chip with its name, plus "+n" */
const ItemSummary: TOC<{ Args: { items: Item[] } }> = <template>
  {{#each @items as |item index|}}
    {{#if (eq index 0)}}
      <div class="flex flex-wrap gap-1 items-center">
        <span
          class="inline-flex items-center gap-1 border-2 border-border rounded-md pr-1 font-mono text-xs"
        >
          <span
            class="inline-flex items-center justify-center bg-red-500 text-white font-bold px-1.5 py-0.5 rounded text-xs"
          >
            {{iidHead item}}
          </span>
          <span class="font-semibold px-0.5">
            {{iidTail item}}
          </span>
        </span>
        <span class="text-muted-foreground truncate max-w-[200px]">
          {{item.name}}
        </span>
        {{#if (additionalCount @items)}}
          <span class="text-xs text-muted-foreground">
            +{{additionalCount @items}}
          </span>
        {{/if}}
      </div>
    {{/if}}
  {{else}}
    <span class="text-muted-foreground">—</span>
  {{/each}}
</template>;

const Spinner: TOC<object> = <template>
  <div class="flex justify-center py-4">
    <div
      class="h-6 w-6 animate-spin border-4 border-primary border-t-transparent rounded-full"
    ></div>
  </div>
</template>;

type SheetBodySignature = {
  Args: Omit<CustomerDetailSheetSignature['Args'], 'open'>;
};

/** One opening of the sheet: created when it opens, so every opening starts fresh */
class CustomerSheetBody extends Component<SheetBodySignature> {
  @service declare toast: ToastService;

  @tracked isEditMode: boolean;
  @tracked values: FormValues;
  /** Values the form was last reset to */
  @tracked initial: FormValues;
  @tracked isDirty = false;
  /** Errors show after the first save attempt and then update on input */
  @tracked wasSubmitted = false;

  @tracked showCancelDialog = false;
  // Whether confirming "Verwerfen" also closes the sheet (the dialog was
  // opened by closing the sheet rather than by "Abbrechen")
  @tracked closeOnDiscard = false;
  @tracked showDeleteDialog = false;
  @tracked showAllRentals = false;
  @tracked showAllReservations = false;
  @tracked registeredOnPickerOpen = false;
  @tracked renewedOnPickerOpen = false;

  @tracked isLoading = false;
  @tracked rentals: RentalExpanded[] = [];
  @tracked reservations: ReservationExpanded[] = [];
  @tracked isLoadingHistory = false;

  help = new HelpCollapsed();
  // Double-submit guard: Enter in a field submits while the button is disabled
  private isSaving = false;
  helpContent = DOCUMENTATION.customerForm;

  constructor(owner: Owner, args: SheetBodySignature['Args']) {
    super(owner, args);
    const customer = args.customer;
    this.isEditMode = !customer?.id;
    this.values = this.initial = customer?.id
      ? {
          iid: String(customer.iid),
          firstname: customer.firstname,
          lastname: customer.lastname,
          email: customer.email || '',
          phone: formatPhoneNumber(customer.phone || ''),
          street: customer.street || '',
          postal_code: customer.postal_code || '',
          city: customer.city || '',
          registered_on: toBusinessDay(customer.registered_on),
          renewed_on: toBusinessDay(customer.renewed_on),
          newsletter: customer.newsletter,
          remark: customer.remark || '',
          highlight_color: customer.highlight_color || '',
        }
      : {
          // empty until the next free iid has loaded
          iid: '',
          firstname: customer?.firstname || '',
          lastname: customer?.lastname || '',
          email: customer?.email || '',
          phone: formatPhoneNumber(customer?.phone || ''),
          street: customer?.street || '',
          postal_code: customer?.postal_code || '',
          city: customer?.city || '',
          registered_on: dateToLocalString(new Date()),
          renewed_on: '',
          newsletter: null,
          remark: '',
          highlight_color: '',
        };

    if (customer?.id) {
      void this.loadHistory(customer);
    } else {
      void this.loadNextIid();
    }
  }

  private get isGone() {
    return isDestroying(this) || isDestroyed(this);
  }

  private async loadNextIid() {
    try {
      const iid = String(await fetchNextIid(collections.customers()));
      if (this.isGone) return;
      // An iid typed in the meantime stays
      if (this.values.iid === '') this.values = { ...this.values, iid };
      this.initial = { ...this.initial, iid };
    } catch (err) {
      if (this.isGone) return;
      // No fallback iid: on a network/auth error any guess is likely taken
      console.error('Error fetching next IID:', err);
      this.toast.error(translate('customers.sheet.next-iid-error'));
    }
  }

  private async loadHistory(customer: Customer) {
    this.isLoadingHistory = true;
    try {
      const rentalsResult = await collections
        .rentals()
        .getList<RentalExpanded>(1, 50, {
          filter: pb.filter('customer={:id}', { id: customer.id }),
          sort: '-rented_on',
          expand: 'customer,items',
        });
      if (this.isGone) return;
      this.rentals = rentalsResult.items;

      const reservationsResult = await collections
        .reservations()
        .getList<ReservationExpanded>(1, 50, {
          filter: pb.filter('customer_iid={:iid}', { iid: customer.iid }),
          sort: '-pickup',
          expand: 'items',
        });
      if (this.isGone) return;
      this.reservations = reservationsResult.items;
    } catch (err) {
      console.error('Error loading history:', err);
    } finally {
      if (!this.isGone) this.isLoadingHistory = false;
    }
  }

  get customer() {
    return this.args.customer;
  }

  get isNewCustomer() {
    return !this.customer?.id;
  }

  get title() {
    return this.isNewCustomer
      ? translate('customers.sheet.new-title')
      : `${this.customer?.firstname} ${this.customer?.lastname}`;
  }

  get errors(): FormErrors {
    return this.wasSubmitted ? validate(this.values) : {};
  }

  get shownRentals() {
    const rentals = this.showAllRentals
      ? this.rentals
      : this.rentals.slice(0, 5);
    return rentals.map((rental) => {
      const status = calculateRentalStatus(rental);
      return {
        rental,
        items: rental.expand?.items || [],
        statusLabel: getRentalStatusLabel(status),
        badgeVariant:
          status === RentalStatus.Overdue
            ? ('destructive' as const)
            : ('secondary' as const),
      };
    });
  }

  get shownReservations() {
    const reservations = this.showAllReservations
      ? this.reservations
      : this.reservations.slice(0, 5);
    return reservations.map((reservation) => ({
      reservation,
      items: reservation.expand?.items || [],
    }));
  }

  get activeRentalCount() {
    return this.rentals.filter((r) => !r.returned_on).length;
  }

  get openReservationCount() {
    return this.reservations.filter((r) => !r.done).length;
  }

  get moreRentals() {
    return this.rentals.length > 5 && !this.isEditMode;
  }

  get moreReservations() {
    return this.reservations.length > 5 && !this.isEditMode;
  }

  get hasAlert() {
    return Boolean(this.customer?.highlight_color || this.customer?.remark);
  }

  get highlightCalloutClass() {
    return `rounded-lg p-4 mb-3 border-l-4 ${
      getHighlightColorClasses(this.customer?.highlight_color)?.callout ?? ''
    }`;
  }

  get highlightBadgeClass() {
    return `inline-block w-4 h-4 rounded ${getHighlightColorClasses(this.customer?.highlight_color)?.solid ?? ''}`;
  }

  // Remark without a colour: yellow
  get remarkCalloutClass() {
    return `rounded-lg p-4 border-l-4 ${
      (
        getHighlightColorClasses(this.customer?.highlight_color) ??
        HIGHLIGHT_COLOR_CLASSES[HighlightColor.Yellow]
      ).callout
    }`;
  }

  setValue<K extends keyof FormValues>(field: K, value: FormValues[K]) {
    this.values = { ...this.values, [field]: value };
    this.isDirty = (Object.keys(this.values) as (keyof FormValues)[]).some(
      (key) => this.values[key] !== this.initial[key],
    );
  }

  get newsletterChoice() {
    const { newsletter } = this.values;
    return newsletter === null ? '' : newsletter ? 'yes' : 'no';
  }

  setText = (field: TextFieldName, event: Event) => {
    this.setValue(
      field,
      (event.target as HTMLInputElement | HTMLTextAreaElement).value,
    );
  };

  setNewsletter = (next: string) => {
    this.setValue('newsletter', next === 'yes');
  };

  setHighlightColor = (color: HighlightColorValue) => {
    this.setValue('highlight_color', color);
  };

  setRenewedToday = () => {
    this.setValue('renewed_on', dateToLocalString(new Date()));
  };

  selectDate = (field: 'registered_on' | 'renewed_on', date: unknown) => {
    if (date instanceof Date) this.setValue(field, dateToLocalString(date));
    this.registeredOnPickerOpen = false;
    this.renewedOnPickerOpen = false;
  };

  setRegisteredOnPickerOpen = (open: boolean) => {
    this.registeredOnPickerOpen = open;
  };

  setRenewedOnPickerOpen = (open: boolean) => {
    this.renewedOnPickerOpen = open;
  };

  resetForm() {
    this.values = this.initial;
    this.isDirty = false;
    this.wasSubmitted = false;
  }

  save = async (event?: Event) => {
    event?.preventDefault();
    this.wasSubmitted = true;
    const firstInvalid = Object.keys(validate(this.values))[0];
    if (firstInvalid) {
      document.getElementById(firstInvalid)?.focus();
      return;
    }
    if (this.isSaving) return;
    this.isSaving = true;
    this.isLoading = true;

    try {
      const data = this.values;
      const customer = this.customer;
      const formData: Partial<Customer> = {
        iid: Number(data.iid),
        firstname: data.firstname,
        lastname: data.lastname,
        email: data.email,
        phone: formatPhoneNumber(data.phone),
        street: data.street,
        postal_code: data.postal_code,
        city: data.city,
        registered_on: data.registered_on,
        renewed_on: data.renewed_on,
        newsletter: data.newsletter === true,
        remark: data.remark,
        highlight_color: data.highlight_color as HighlightColor | '',
      };

      if (customer?.id) {
        const saved = await collections
          .customers()
          .update<Customer>(customer.id, formData);
        this.toast.success(translate('customers.sheet.updated'));
        this.args.onSave?.(saved);
      } else {
        const saved = await collections.customers().create<Customer>(formData);
        this.toast.success(translate('customers.sheet.created'));
        this.args.onSave?.(saved);
      }
      this.args.onOpenChange(false);
    } catch (err) {
      console.error('Error saving customer:', err);
      this.toast.error(translate('customers.sheet.save-error'));
    } finally {
      this.isSaving = false;
      if (!this.isGone) this.isLoading = false;
    }
  };

  cancel = () => {
    if (this.isDirty) {
      this.closeOnDiscard = false;
      this.showCancelDialog = true;
    } else if (this.isNewCustomer) {
      this.args.onOpenChange(false);
    } else {
      this.isEditMode = false;
    }
  };

  confirmCancel = () => {
    this.showCancelDialog = false;
    if (this.isNewCustomer) {
      this.args.onOpenChange(false);
    } else {
      this.resetForm();
      this.isEditMode = false;
      if (this.closeOnDiscard) this.args.onOpenChange(false);
    }
  };

  deleteCustomer = async () => {
    const customer = this.customer;
    if (!customer?.id) return;

    this.isLoading = true;
    try {
      await collections.customers().delete(customer.id);
      this.toast.success(translate('customers.sheet.deleted'));
      if (!this.isGone) this.showDeleteDialog = false;
      this.args.onSave?.(customer);
      this.args.onOpenChange(false);
    } catch (err) {
      console.error('Error deleting customer:', err);
      this.toast.error(translate('customers.sheet.delete-error'));
    } finally {
      if (!this.isGone) this.isLoading = false;
    }
  };

  handleSheetOpenChange = (open: boolean) => {
    if (!open && this.isDirty) {
      this.closeOnDiscard = true;
      this.showCancelDialog = true;
    } else {
      this.args.onOpenChange(open);
    }
  };

  // The sheet component has no Escape handling of its own
  handleKeydown = (event: KeyboardEvent) => {
    if (event.key !== 'Escape') return;
    if (this.registeredOnPickerOpen || this.renewedOnPickerOpen) {
      this.registeredOnPickerOpen = this.renewedOnPickerOpen = false;
    } else {
      this.handleSheetOpenChange(false);
    }
  };

  close = () => {
    this.args.onOpenChange(false);
  };

  startEdit = () => {
    this.isEditMode = true;
  };

  setShowCancelDialog = (open: boolean) => {
    this.showCancelDialog = open;
  };

  setShowDeleteDialog = (open: boolean) => {
    this.showDeleteDialog = open;
  };

  toggleShowAllRentals = () => {
    this.showAllRentals = !this.showAllRentals;
  };

  toggleShowAllReservations = () => {
    this.showAllReservations = !this.showAllReservations;
  };

  // ponytail: no-op, the Ember app has no print components yet
  print = () => {
    const customer = this.customer;
    if (!customer) return;

    try {
      const printContent = generateCustomerPrintContent({
        customer,
        rentals: this.rentals,
        reservations: this.reservations,
      });

      const printWindow = window.open('', '_blank');
      if (printWindow) {
        printWindow.document.write(printContent);
        printWindow.document.close();
        printWindow.focus();

        printWindow.onload = () => {
          printWindow.print();
        };
      } else {
        this.toast.error(translate('customers.sheet.popup-blocked'));
      }
    } catch (err) {
      console.error('Error generating print content:', err);
      this.toast.error(translate('customers.sheet.print-error'));
    }
  };

  <template>
    <Sheet @open={{true}} @onOpenChange={{this.handleSheetOpenChange}}>
      <SheetContent
        @class="group/sheet w-full sm:max-w-4xl flex flex-col overflow-hidden"
        {{on "keydown" this.handleKeydown}}
      >
        <SheetHeader @class="border-b pb-6 mb-6 px-6 shrink-0">
          <div class="flex items-start justify-between gap-4">
            <div class="flex-1 min-w-0">
              <div class="flex items-baseline gap-3 mb-2">
                <SheetTitle @class="text-2xl">
                  {{this.title}}
                </SheetTitle>
                {{#unless this.isNewCustomer}}
                  <span class="font-mono text-lg text-primary font-semibold">
                    #{{paddedIid this.customer.iid}}
                  </span>
                {{/unless}}
              </div>
              {{#unless this.isNewCustomer}}
                {{#if this.customer}}
                  <div class="flex gap-4 text-sm text-muted-foreground">
                    {{#if this.customer.email}}
                      <span>{{this.customer.email}}</span>
                    {{/if}}
                    {{#if this.customer.phone}}
                      <span>•</span>
                      <span>{{formatPhoneNumber this.customer.phone}}</span>
                    {{/if}}
                  </div>
                {{/if}}
              {{/unless}}
            </div>
          </div>
        </SheetHeader>

        <div class="flex-1 overflow-y-auto">
          {{#unless this.isNewCustomer}}
            {{#unless this.isEditMode}}
              <div class="grid grid-cols-3 gap-4 mb-6 px-6">
                <div class="border rounded-lg p-4 bg-muted/50">
                  <div
                    class="text-sm font-medium text-muted-foreground mb-1"
                  >{{t "customers.sheet.stats.active-rentals"}}</div>
                  <div class="text-2xl font-bold">
                    {{this.activeRentalCount}}
                  </div>
                </div>
                <div class="border rounded-lg p-4 bg-muted/50">
                  <div
                    class="text-sm font-medium text-muted-foreground mb-1"
                  >{{t "customers.sheet.stats.total-rentals"}}</div>
                  <div class="text-2xl font-bold">
                    {{this.rentals.length}}
                  </div>
                </div>
                <div class="border rounded-lg p-4 bg-muted/50">
                  <div
                    class="text-sm font-medium text-muted-foreground mb-1"
                  >{{t "customers.sheet.stats.open-reservations"}}</div>
                  <div class="text-2xl font-bold">
                    {{this.openReservationCount}}
                  </div>
                </div>
              </div>

              {{#if this.hasAlert}}
                <div class="px-6 mb-6">
                  {{#if this.customer.highlight_color}}
                    <div class={{this.highlightCalloutClass}}>
                      <div class="flex items-center gap-2">
                        <span class={{this.highlightBadgeClass}}></span>
                        <span class="text-sm font-medium">{{t
                            "customers.sheet.highlighted"
                          }}</span>
                      </div>
                    </div>
                  {{/if}}
                  {{#if this.customer.remark}}
                    <div class={{this.remarkCalloutClass}}>
                      <div class="text-base font-semibold mb-1">{{t
                          "customers.sheet.important-note"
                        }}</div>
                      <p
                        class="text-base whitespace-pre-wrap"
                      >{{this.customer.remark}}</p>
                    </div>
                  {{/if}}
                </div>
              {{/if}}
            {{/unless}}
          {{/unless}}

          <form
            class={{if this.isEditMode "space-y-6 px-6" "space-y-4 px-6"}}
            {{on "submit" this.save}}
          >
            {{#if this.isEditMode}}
              <section class="rounded-lg border bg-muted/30 p-4 space-y-3">
                <div class="flex items-center gap-2 mb-1">
                  <UserIcon class="size-4 text-muted-foreground" />
                  <h3 class="font-semibold text-base">{{t
                      "customers.sheet.section.basic"
                    }}</h3>
                </div>
                <div class="space-y-3">
                  <TextField
                    @id="iid"
                    @label={{t "customers.field.iid"}}
                    @type="number"
                    @value={{this.values.iid}}
                    @error={{this.errors.iid}}
                    @onInput={{fn this.setText "iid"}}
                  />

                  <div class="grid grid-cols-2 gap-3">
                    <TextField
                      @id="firstname"
                      @label={{t "customers.field.firstname"}}
                      @value={{this.values.firstname}}
                      @error={{this.errors.firstname}}
                      @onInput={{fn this.setText "firstname"}}
                    />
                    <TextField
                      @id="lastname"
                      @label={{t "customers.field.lastname"}}
                      @value={{this.values.lastname}}
                      @error={{this.errors.lastname}}
                      @onInput={{fn this.setText "lastname"}}
                    />
                  </div>

                  <div class="grid grid-cols-2 gap-3">
                    <TextField
                      @id="email"
                      @label={{t "customers.field.email"}}
                      @type="email"
                      @value={{this.values.email}}
                      @error={{this.errors.email}}
                      @onInput={{fn this.setText "email"}}
                    />
                    <TextField
                      @id="phone"
                      @label={{t "customers.field.phone"}}
                      @value={{this.values.phone}}
                      @error={{this.errors.phone}}
                      @onInput={{fn this.setText "phone"}}
                    />
                  </div>
                </div>
              </section>

              <section class="rounded-lg border bg-muted/30 p-4 space-y-3">
                <div class="flex items-center gap-2 mb-1">
                  <MapPinIcon class="size-4 text-muted-foreground" />
                  <h3 class="font-semibold text-base">{{t
                      "customers.sheet.section.address"
                    }}</h3>
                </div>
                <div class="grid grid-cols-2 gap-3">
                  <TextField
                    class="col-span-2"
                    @id="street"
                    @label={{t "customers.field.street"}}
                    @value={{this.values.street}}
                    @onInput={{fn this.setText "street"}}
                  />
                  <TextField
                    @id="postal_code"
                    @label={{t "customers.field.postal-code"}}
                    @value={{this.values.postal_code}}
                    @onInput={{fn this.setText "postal_code"}}
                  />
                  <TextField
                    @id="city"
                    @label={{t "customers.field.city"}}
                    @value={{this.values.city}}
                    @onInput={{fn this.setText "city"}}
                  />
                </div>
              </section>

              <section class="rounded-lg border bg-muted/30 p-4 space-y-3">
                <div class="flex items-center gap-2 mb-1">
                  <CalendarIcon class="size-4 text-muted-foreground" />
                  <h3 class="font-semibold text-base">{{t
                      "customers.sheet.section.registration"
                    }}</h3>
                </div>
                <div class="space-y-3">
                  <div class="grid grid-cols-2 gap-3">
                    <div>
                      <Label @for="registered_on">{{t
                          "customers.field.registered-on"
                        }}</Label>
                      <div class="relative mt-1.5">
                        <Input
                          id="registered_on"
                          @class="bg-background pr-10 cursor-pointer"
                          value={{longDate this.values.registered_on}}
                          placeholder={{t
                            "customers.sheet.choose-date-placeholder"
                          }}
                          readonly
                          {{on
                            "click"
                            (fn this.setRegisteredOnPickerOpen true)
                          }}
                        />
                        <Popover
                          @open={{this.registeredOnPickerOpen}}
                          @onOpenChange={{this.setRegisteredOnPickerOpen}}
                        >
                          <PopoverTrigger @asChild={{true}} as |trigger|>
                            <Button
                              @variant="ghost"
                              @class="absolute top-1/2 right-2 size-6 -translate-y-1/2"
                              {{trigger.modifiers}}
                            >
                              <CalendarIcon class="size-3.5" />
                              <span class="sr-only">{{t
                                  "customers.sheet.choose-date"
                                }}</span>
                            </Button>
                          </PopoverTrigger>
                          <PopoverContent
                            @class="w-auto overflow-hidden p-0"
                            @align="end"
                            @sideOffset={{10}}
                          >
                            <Calendar
                              @mode="single"
                              @selected={{toDate this.values.registered_on}}
                              @captionLayout="dropdown"
                              @startMonth={{CALENDAR_START}}
                              @endMonth={{CALENDAR_END}}
                              @onSelect={{fn this.selectDate "registered_on"}}
                            />
                          </PopoverContent>
                        </Popover>
                      </div>
                    </div>

                    <div>
                      <Label @for="renewed_on">{{t
                          "customers.field.renewed-on"
                        }}</Label>
                      <div class="flex gap-2 mt-1.5">
                        <div class="relative flex-1">
                          <Input
                            id="renewed_on"
                            @class="bg-background pr-10 cursor-pointer"
                            value={{longDate this.values.renewed_on}}
                            placeholder={{t
                              "customers.sheet.choose-date-placeholder"
                            }}
                            readonly
                            {{on "click" (fn this.setRenewedOnPickerOpen true)}}
                          />
                          <Popover
                            @open={{this.renewedOnPickerOpen}}
                            @onOpenChange={{this.setRenewedOnPickerOpen}}
                          >
                            <PopoverTrigger @asChild={{true}} as |trigger|>
                              <Button
                                @variant="ghost"
                                @class="absolute top-1/2 right-2 size-6 -translate-y-1/2"
                                {{trigger.modifiers}}
                              >
                                <CalendarIcon class="size-3.5" />
                                <span class="sr-only">{{t
                                    "customers.sheet.choose-date"
                                  }}</span>
                              </Button>
                            </PopoverTrigger>
                            <PopoverContent
                              @class="w-auto overflow-hidden p-0"
                              @align="end"
                              @sideOffset={{10}}
                            >
                              <Calendar
                                @mode="single"
                                @selected={{toDate this.values.renewed_on}}
                                @captionLayout="dropdown"
                                @startMonth={{CALENDAR_START}}
                                @endMonth={{CALENDAR_END}}
                                @onSelect={{fn this.selectDate "renewed_on"}}
                              />
                            </PopoverContent>
                          </Popover>
                        </div>
                        <Button
                          @variant="outline"
                          @size="sm"
                          @class="px-3"
                          title={{t "customers.sheet.today"}}
                          {{on "click" this.setRenewedToday}}
                        >
                          {{t "customers.sheet.today"}}
                        </Button>
                      </div>
                    </div>
                  </div>

                  <div>
                    <Label
                      id="customer-newsletter-label"
                      @class="text-sm font-medium"
                    >{{t "customers.field.newsletter"}}</Label>
                    <RadioGroup
                      @value={{this.newsletterChoice}}
                      @onValueChange={{this.setNewsletter}}
                      @class="flex gap-6 mt-2"
                      aria-labelledby="customer-newsletter-label"
                      aria-invalid={{if this.errors.newsletter "true"}}
                      aria-describedby={{if
                        this.errors.newsletter
                        "customer-newsletter-error"
                      }}
                    >
                      <div class="flex items-center gap-2">
                        <RadioGroupItem @value="yes" id="newsletter-yes" />
                        <Label @for="newsletter-yes" @class="font-normal">{{t
                            "common.yes"
                          }}</Label>
                      </div>
                      <div class="flex items-center gap-2">
                        <RadioGroupItem @value="no" id="newsletter-no" />
                        <Label @for="newsletter-no" @class="font-normal">{{t
                            "common.no"
                          }}</Label>
                      </div>
                    </RadioGroup>
                    {{#if this.errors.newsletter}}
                      <p
                        id="customer-newsletter-error"
                        class="text-sm text-destructive mt-1"
                      >
                        {{this.errors.newsletter}}
                      </p>
                    {{/if}}
                  </div>
                </div>
              </section>

              <section class="rounded-lg border bg-muted/30 p-4 space-y-3">
                <div class="flex items-center gap-2 mb-1">
                  <PaletteIcon class="size-4 text-muted-foreground" />
                  <h3 class="font-semibold text-base">{{t
                      "customers.sheet.section.additional"
                    }}</h3>
                </div>
                <div class="space-y-3">
                  <div>
                    <Label
                      id="customer-highlight-color-label"
                      @class="text-sm font-medium mb-2 block"
                    >{{t "customers.field.highlight-color"}}</Label>
                    <HighlightColorPicker
                      @value={{this.values.highlight_color}}
                      @onChange={{this.setHighlightColor}}
                      @labelledBy="customer-highlight-color-label"
                      @swatchClass="w-12 h-12"
                      @class="mt-2"
                    >
                      <:icon as |color|>
                        {{#if (eq color "green")}}
                          <Heart
                            aria-hidden="true"
                            class="h-5 w-5 text-green-600 dark:text-green-400 fill-green-600 dark:fill-green-400"
                          />
                        {{/if}}
                      </:icon>
                    </HighlightColorPicker>
                  </div>

                  <div>
                    <Label @for="remark">{{t "customers.field.remark"}}</Label>
                    <Textarea
                      id="remark"
                      @class="mt-1.5"
                      rows="3"
                      value={{this.values.remark}}
                      {{on "input" (fn this.setText "remark")}}
                    />
                  </div>
                </div>
              </section>
            {{else}}
              <section>
                <div class="border rounded-lg p-4 bg-muted/30 space-y-3">
                  {{#if this.customer.email}}
                    <div class="flex items-center gap-3">
                      <MailIcon class="size-5 text-muted-foreground shrink-0" />
                      <a
                        href={{concat "mailto:" this.customer.email}}
                        class="text-base hover:underline"
                      >
                        {{this.customer.email}}
                      </a>
                    </div>
                  {{/if}}
                  {{#if this.customer.phone}}
                    <div class="flex items-center gap-3">
                      <PhoneIcon
                        class="size-5 text-muted-foreground shrink-0"
                      />
                      <a
                        href={{concat
                          "tel:"
                          (formatPhoneNumberForTel this.customer.phone)
                        }}
                        class="text-base hover:underline"
                      >
                        {{formatPhoneNumber this.customer.phone}}
                      </a>
                    </div>
                  {{/if}}
                  {{#unless this.customer.email}}
                    {{#unless this.customer.phone}}
                      <p class="text-sm text-muted-foreground italic">{{t
                          "customers.sheet.no-contact"
                        }}</p>
                    {{/unless}}
                  {{/unless}}
                </div>
              </section>

              {{#if this.customer}}
                {{#if (hasAddress this.customer)}}
                  <section>
                    <a
                      href={{mapsUrl this.customer}}
                      target="_blank"
                      rel="noopener noreferrer"
                      class="block border rounded-lg p-4 bg-muted/30 hover:bg-muted/50 hover:underline transition-colors cursor-pointer"
                    >
                      <div class="flex items-start gap-3">
                        <MapPinIcon
                          class="size-5 text-muted-foreground shrink-0 mt-0.5"
                        />
                        <div class="text-base">
                          {{#if this.customer.street}}
                            <div>{{this.customer.street}}</div>
                          {{/if}}
                          {{#if (hasTown this.customer)}}
                            <div>{{this.customer.postal_code}}
                              {{this.customer.city}}</div>
                          {{/if}}
                        </div>
                      </div>
                    </a>
                  </section>
                {{/if}}
              {{/if}}

              <section>
                <div class="flex flex-wrap gap-4 text-sm text-muted-foreground">
                  <div class="flex items-center gap-2">
                    <CalendarIcon class="size-4" />
                    <span>{{t
                        "customers.sheet.registered"
                        date=(if
                          this.customer
                          (formatDate this.customer.registered_on)
                          "—"
                        )
                      }}</span>
                  </div>
                  {{#if this.customer.renewed_on}}
                    <div class="flex items-center gap-2">
                      <span>•</span>
                      <span>{{t
                          "customers.sheet.renewed"
                          date=(formatDate this.customer.renewed_on)
                        }}</span>
                    </div>
                  {{/if}}
                  {{#if this.customer.newsletter}}
                    <div class="flex items-center gap-2">
                      <span>•</span>
                      <Badge @variant="secondary" @class="text-xs">{{t
                          "customers.column.newsletter"
                        }}</Badge>
                    </div>
                  {{/if}}
                </div>
              </section>
            {{/if}}

            {{#unless this.isNewCustomer}}
              <section class="space-y-3">
                <div
                  class="border-b pb-1 mb-2 flex items-center justify-between"
                >
                  <h3 class="font-semibold text-base">{{t
                      "customers.sheet.reservations.title"
                    }}</h3>
                  {{#if this.moreReservations}}
                    <Button
                      @variant="ghost"
                      @size="sm"
                      @class="text-xs"
                      {{on "click" this.toggleShowAllReservations}}
                    >
                      {{#if this.showAllReservations}}
                        {{t "common.show-less"}}
                      {{else}}
                        {{t "common.show-all" count=this.reservations.length}}
                      {{/if}}
                    </Button>
                  {{/if}}
                </div>
                {{#if this.isLoadingHistory}}
                  <Spinner />
                {{else if this.reservations.length}}
                  <div class="border rounded-lg overflow-hidden shadow-sm">
                    <table class="w-full text-sm">
                      <thead class="bg-muted/70">
                        <tr class="border-b">
                          <th class="px-3 py-2 text-left font-semibold">{{t
                              "customers.sheet.reservations.pickup"
                            }}</th>
                          <th class="px-3 py-2 text-left font-semibold">{{t
                              "customers.sheet.history.items"
                            }}</th>
                          <th class="px-3 py-2 text-left font-semibold">{{t
                              "customers.sheet.history.status"
                            }}</th>
                          <th class="px-3 py-2 text-left font-semibold">{{t
                              "customers.sheet.reservations.comment"
                            }}</th>
                        </tr>
                      </thead>
                      <tbody class="bg-background">
                        {{#each
                          this.shownReservations key="reservation.id"
                          as |row|
                        }}
                          <tr
                            class="border-b last:border-0 hover:bg-muted/30 transition-colors"
                          >
                            <td class="px-3 py-2 font-medium">{{formatDate
                                row.reservation.pickup
                              }}</td>
                            <td class="px-3 py-2">
                              <ItemSummary @items={{row.items}} />
                            </td>
                            <td class="px-3 py-2">
                              <Badge
                                @variant={{if
                                  row.reservation.done
                                  "secondary"
                                  "default"
                                }}
                              >
                                {{if
                                  row.reservation.done
                                  (t "customers.sheet.reservations.done")
                                  (t "customers.sheet.reservations.open")
                                }}
                              </Badge>
                            </td>
                            <td class="px-3 py-2 text-muted-foreground">{{if
                                row.reservation.comments
                                row.reservation.comments
                                "—"
                              }}</td>
                          </tr>
                        {{/each}}
                      </tbody>
                    </table>
                  </div>
                {{else}}
                  <p
                    class="text-sm text-muted-foreground py-3 text-center bg-muted/30 rounded-md"
                  >
                    {{t "customers.sheet.reservations.empty"}}
                  </p>
                {{/if}}
              </section>

              <section class="space-y-3">
                <div
                  class="border-b pb-1 mb-2 flex items-center justify-between"
                >
                  <h3 class="font-semibold text-base">{{t
                      "customers.sheet.history.title"
                    }}</h3>
                  {{#if this.moreRentals}}
                    <Button
                      @variant="ghost"
                      @size="sm"
                      @class="text-xs"
                      {{on "click" this.toggleShowAllRentals}}
                    >
                      {{#if this.showAllRentals}}
                        {{t "common.show-less"}}
                      {{else}}
                        {{t "common.show-all" count=this.rentals.length}}
                      {{/if}}
                    </Button>
                  {{/if}}
                </div>
                {{#if this.isLoadingHistory}}
                  <Spinner />
                {{else if this.rentals.length}}
                  <div class="border rounded-lg overflow-hidden shadow-sm">
                    <table class="w-full text-sm">
                      <thead class="bg-muted/70">
                        <tr class="border-b">
                          <th class="px-3 py-2 text-left font-semibold">{{t
                              "customers.sheet.history.rented-on"
                            }}</th>
                          <th class="px-3 py-2 text-left font-semibold">{{t
                              "customers.sheet.history.returned-on"
                            }}</th>
                          <th class="px-3 py-2 text-left font-semibold">{{t
                              "customers.sheet.history.items"
                            }}</th>
                          <th class="px-3 py-2 text-left font-semibold">{{t
                              "customers.sheet.history.status"
                            }}</th>
                        </tr>
                      </thead>
                      <tbody class="bg-background">
                        {{#each this.shownRentals key="rental.id" as |row|}}
                          <tr
                            class="border-b last:border-0 hover:bg-muted/30 transition-colors"
                          >
                            <td class="px-3 py-2 font-medium">{{formatDate
                                row.rental.rented_on
                              }}</td>
                            <td class="px-3 py-2 text-muted-foreground">
                              {{if
                                row.rental.returned_on
                                (formatDate row.rental.returned_on)
                                "—"
                              }}
                            </td>
                            <td class="px-3 py-2">
                              <ItemSummary @items={{row.items}} />
                            </td>
                            <td class="px-3 py-2">
                              <Badge @variant={{row.badgeVariant}}>
                                {{row.statusLabel}}
                              </Badge>
                            </td>
                          </tr>
                        {{/each}}
                      </tbody>
                    </table>
                  </div>
                {{else}}
                  <p
                    class="text-sm text-muted-foreground py-3 text-center bg-muted/30 rounded-md"
                  >
                    {{t "customers.sheet.history.empty"}}
                  </p>
                {{/if}}
              </section>
            {{/unless}}
          </form>
        </div>

        {{#if this.isEditMode}}
          <SheetFooter @class="border-t pt-4 px-6 shrink-0 bg-background">
            <Button
              @variant="outline"
              @disabled={{this.isLoading}}
              {{on "click" this.cancel}}
            >
              <XIcon class="size-4 mr-2" />
              {{t "common.cancel"}}
            </Button>
            <Button
              @type="submit"
              @disabled={{this.isLoading}}
              {{on "click" this.save}}
            >
              <SaveIcon class="size-4 mr-2" />
              {{if this.isLoading (t "common.saving") (t "common.save")}}
            </Button>
          </SheetFooter>
        {{else}}
          {{#unless this.isNewCustomer}}
            <SheetFooter @class="border-t pt-4 px-6 shrink-0 bg-background">
              <div class="flex justify-between w-full gap-2">
                <div class="flex gap-2">
                  <Button @variant="outline" {{on "click" this.close}}>
                    <XIcon class="size-4 mr-2" />
                    {{t "common.close"}}
                  </Button>
                  <Button
                    @variant="destructive"
                    @disabled={{this.isLoading}}
                    {{on "click" (fn this.setShowDeleteDialog true)}}
                  >
                    <Trash2Icon class="size-4 mr-2" />
                    {{t "common.delete"}}
                  </Button>
                </div>
                <div class="flex gap-2">
                  <Button @variant="outline" {{on "click" this.print}}>
                    <PrinterIcon class="size-4 mr-2" />
                    {{t "common.print"}}
                  </Button>
                  <Button @variant="outline" {{on "click" this.startEdit}}>
                    <PencilIcon class="size-4 mr-2" />
                    {{t "common.edit"}}
                  </Button>
                </div>
              </div>
            </SheetFooter>
          {{/unless}}
        {{/if}}

        <div
          data-slot="sheet-overlay-content"
          class="pointer-events-none fixed inset-0 animate-in fade-in-0 delay-500 fill-mode-backwards group-data-[state=closed]/sheet:hidden [&>*]:pointer-events-auto"
        >
          {{#if this.isEditMode}}
            <FormHelpPanel
              @content={{this.helpContent}}
              @isCollapsed={{this.help.isCollapsed}}
              @onToggle={{this.help.toggle}}
            />
          {{/if}}
        </div>
      </SheetContent>
    </Sheet>

    <Dialog
      @open={{this.showCancelDialog}}
      @onOpenChange={{this.setShowCancelDialog}}
    >
      <DialogContent>
        <DialogHeader>
          <DialogTitle>{{t "customers.sheet.discard.title"}}</DialogTitle>
          <DialogDescription>
            {{t "customers.sheet.discard.description"}}
          </DialogDescription>
        </DialogHeader>
        <DialogFooter>
          <Button
            @variant="outline"
            {{on "click" (fn this.setShowCancelDialog false)}}
          >
            {{t "common.back"}}
          </Button>
          <Button @variant="destructive" {{on "click" this.confirmCancel}}>
            {{t "customers.sheet.discard.confirm"}}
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
          <DialogTitle>{{t "customers.sheet.delete.title"}}</DialogTitle>
          <DialogDescription>
            {{t "customers.sheet.delete.description"}}
          </DialogDescription>
        </DialogHeader>
        <DialogFooter>
          <Button
            @variant="outline"
            {{on "click" (fn this.setShowDeleteDialog false)}}
          >
            {{t "common.cancel"}}
          </Button>
          <Button
            @variant="destructive"
            @disabled={{this.isLoading}}
            {{on "click" this.deleteCustomer}}
          >
            {{t "common.delete"}}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  </template>
}

function hasAddress(customer: Customer) {
  return Boolean(customer.street || customer.city);
}

function hasTown(customer: Customer) {
  return Boolean(customer.postal_code || customer.city);
}

// Keyed on the customer, so a different record while open starts a fresh form
const CustomerDetailSheet: TOC<CustomerDetailSheetSignature> = <template>
  {{#if @open}}
    {{#each (array @customer) key="@identity" as |customer|}}
      <CustomerSheetBody
        @customer={{customer}}
        @onOpenChange={{@onOpenChange}}
        @onSave={{@onSave}}
      />
    {{/each}}
  {{/if}}
</template>;

export { CustomerDetailSheet };
