import { isDestroyed, isDestroying } from '@ember/destroyable';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { service } from '@ember/service';
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { format } from 'date-fns';
import { modifier } from 'ember-modifier';
import { and, eq, not } from 'ember-truth-helpers';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Calendar } from '@/components/ui/calendar';
import {
  Command,
  CommandEmpty,
  CommandInput,
  CommandList,
} from '@/components/ui/command';
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog';
import { FormattedId } from '@/components/ui/formatted-id';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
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
import { DOCUMENTATION } from '@/lib/constants/documentation';
import {
  fromLocalInput,
  searchCustomers,
  searchItems,
  toLocalInput,
  validateReservation,
  type ReservationFormErrors,
  type ReservationFormValues,
} from '@/lib/reservations/reservation-form';
import { collections, pb } from '@/lib/pocketbase/client';
import { cn } from '@/lib/utils';
import {
  formatCurrency,
  formatDate,
  formatPhoneNumber,
} from '@/lib/utils/formatting';
import type ToastService from '@/services/toast';
import {
  ItemStatus,
  type Customer,
  type Item,
  type Reservation,
  type ReservationExpanded,
} from '@/types';
import ArrowRightIcon from '~icons/lucide/arrow-right';
import CalendarIcon from '~icons/lucide/calendar';
import CheckIcon from '~icons/lucide/check';
import ChevronsUpDownIcon from '~icons/lucide/chevrons-up-down';
import PlusIcon from '~icons/lucide/plus';
import SaveIcon from '~icons/lucide/save';
import Trash2Icon from '~icons/lucide/trash-2';
import UserPlusIcon from '~icons/lucide/user-plus';
import XIcon from '~icons/lucide/x';
import { CustomerDetailSheet } from './customer-detail-sheet';
import { FormHelpPanel, HelpCollapsed } from './form-help-panel';
import {
  SearchResultGroup,
  SearchResultItem,
} from './reservation/search-results';
import { currentLocale } from '@/lib/i18n';

export interface ReservationDetailSheetSignature {
  Args: {
    reservation: ReservationExpanded | null;
    open: boolean;
    onOpenChange: (open: boolean) => void;
    onSave?: (reservation: Reservation) => void;
    onConvertToRental?: (reservation: ReservationExpanded) => void;
  };
}

type TextField =
  'customerName' | 'customerPhone' | 'customerEmail' | 'comments';

const PICKER_DEBOUNCE_MS = 300;

const START_MONTH = new Date(2020, 0);
const END_MONTH = new Date(2030, 11);

const pad4 = (iid: number) => String(iid).padStart(4, '0');
const itemLabel = (item: Item) => `${item.name} (#${pad4(item.iid)})`;

class ReservationDetailSheet extends Component<ReservationDetailSheetSignature> {
  @service declare toast: ToastService;

  @tracked isLoading = false;
  @tracked showCancelDialog = false;
  @tracked showDeleteDialog = false;
  @tracked showCustomerSheet = false;
  help = new HelpCollapsed();
  @tracked newCustomerData: Partial<Customer> | null = null;

  @tracked customerSearch = '';
  @tracked customerResults: Customer[] = [];
  @tracked selectedCustomer: Customer | null = null;
  @tracked customerSearchOpen = false;
  @tracked isSearchingCustomers = false;

  @tracked itemSearch = '';
  @tracked itemResults: Item[] = [];
  @tracked selectedItems: Item[] = [];
  @tracked itemSearchOpen = false;
  @tracked isSearchingItems = false;

  @tracked pickupDatePickerOpen = false;

  @tracked customerIid: number | undefined = undefined;
  @tracked customerName = '';
  @tracked customerPhone = '';
  @tracked customerEmail = '';
  @tracked isNewCustomer = false;
  @tracked pickup = toLocalInput(new Date());
  @tracked comments = '';
  @tracked done = false;
  @tracked onPremises = false;

  @tracked errors: ReservationFormErrors = {};
  @tracked isDirty = false;
  submitted = false;
  defaults = '';
  isSaving = false;
  loadId = 0;
  customerSearchTimer?: ReturnType<typeof setTimeout>;
  itemSearchTimer?: ReturnType<typeof setTimeout>;

  willDestroy() {
    super.willDestroy();
    clearTimeout(this.customerSearchTimer);
    clearTimeout(this.itemSearchTimer);
  }

  get isGone() {
    return isDestroying(this) || isDestroyed(this);
  }

  get isNewReservation() {
    return !this.args.reservation?.id;
  }

  get values(): ReservationFormValues {
    return {
      customer_iid: this.customerIid,
      customer_name: this.customerName,
      customer_phone: this.customerPhone,
      customer_email: this.customerEmail,
      is_new_customer: this.isNewCustomer,
      item_ids: this.selectedItems.map((item) => item.id),
      pickup: this.pickup,
      comments: this.comments,
      done: this.done,
      on_premises: this.onPremises,
    };
  }

  get firstCustomerId() {
    return this.customerResults[0]?.id;
  }

  get firstItemId() {
    return this.itemResults.find((item) => !this.isItemSelected(item))?.id;
  }

  get customerFieldsReadOnly() {
    return !this.isNewCustomer && !!this.selectedCustomer;
  }

  get pickupDate() {
    return this.pickup ? new Date(this.pickup) : undefined;
  }

  get pickupDateLabel() {
    return (
      this.pickupDate?.toLocaleDateString(currentLocale(), {
        day: '2-digit',
        month: 'long',
        year: 'numeric',
      }) ?? ''
    );
  }

  get pickupTime() {
    return this.pickup ? this.pickup.slice(11, 16) : '10:00';
  }

  // Deferred: load() writes tracked state that this render has read.
  syncForm = modifier(
    (
      _element: HTMLElement,
      [reservation, open]: [ReservationExpanded | null, boolean],
    ) => {
      // a customer lookup still running belongs to the previous reservation
      const loadId = ++this.loadId;
      if (!open) return;
      queueMicrotask(() => {
        if (!this.isGone && loadId === this.loadId) void this.load(reservation);
      });
    },
  );

  async load(reservation: ReservationExpanded | null) {
    const loadId = this.loadId;
    if (reservation) {
      let customer: Customer | null = null;
      if (reservation.customer_iid && !reservation.is_new_customer) {
        try {
          customer = await collections
            .customers()
            .getFirstListItem<Customer>(`iid=${reservation.customer_iid}`);
        } catch (err) {
          if (this.isGone || loadId !== this.loadId) return;
          console.error('Error loading customer:', err);
        }
        if (this.isGone || loadId !== this.loadId) return;
      }
      this.selectedCustomer = customer;
      this.selectedItems = reservation.expand?.items?.length
        ? reservation.expand.items
        : [];
      this.customerIid = reservation.customer_iid || undefined;
      this.customerName = reservation.customer_name;
      this.customerPhone = formatPhoneNumber(reservation.customer_phone || '');
      this.customerEmail = reservation.customer_email || '';
      this.isNewCustomer = reservation.is_new_customer;
      this.pickup = toLocalInput(new Date(reservation.pickup));
      this.comments = reservation.comments || '';
      this.done = reservation.done;
      this.onPremises = reservation.on_premises;
    } else {
      this.selectedCustomer = null;
      this.selectedItems = [];
      this.customerIid = undefined;
      this.customerName = '';
      this.customerPhone = '';
      this.customerEmail = '';
      this.isNewCustomer = false;
      this.pickup = toLocalInput(new Date());
      this.comments = '';
      this.done = false;
      this.onPremises = false;
    }
    this.defaults = JSON.stringify(this.values);
    this.isDirty = false;
    this.errors = {};
    this.submitted = false;
    this.autofillCustomer();
  }

  // Not counted as a change until the next edit, as in react-hook-form.
  autofillCustomer() {
    const customer = this.selectedCustomer;
    if (this.isNewCustomer || !customer) return;
    this.customerName = `${customer.firstname} ${customer.lastname}`;
    this.customerPhone = formatPhoneNumber(customer.phone || '');
    this.customerEmail = customer.email || '';
  }

  markDirty() {
    this.isDirty = JSON.stringify(this.values) !== this.defaults;
  }

  setText = (field: TextField, event: Event) => {
    this[field] = (event.target as HTMLInputElement).value;
    this.markDirty();
    if (!this.submitted) return;
    const errors = validateReservation(this.values);
    if (field === 'customerPhone') {
      this.errors = { ...this.errors, customer_phone: errors.customer_phone };
    } else if (field === 'customerEmail') {
      this.errors = { ...this.errors, customer_email: errors.customer_email };
    }
  };

  setChecked = (field: 'done' | 'onPremises', event: Event) => {
    this[field] = (event.target as HTMLInputElement).checked;
    this.markDirty();
  };

  toggleNewCustomer = () => {
    this.isNewCustomer = !this.isNewCustomer;
    this.markDirty();
    this.autofillCustomer();
  };

  setCustomerSearch = (event: Event) => {
    const term = (event.target as HTMLInputElement).value;
    this.customerSearch = term;
    clearTimeout(this.customerSearchTimer);
    if (term.length < 2) {
      this.customerResults = [];
      return;
    }
    this.customerSearchTimer = setTimeout(() => {
      void this.runCustomerSearch(term);
    }, PICKER_DEBOUNCE_MS);
  };

  async runCustomerSearch(term: string) {
    this.isSearchingCustomers = true;
    try {
      const results = await searchCustomers(term);
      if (this.isGone) return;
      if (term === this.customerSearch) this.customerResults = results;
    } catch (err) {
      console.error('Error searching customers:', err);
    } finally {
      if (!this.isGone) this.isSearchingCustomers = false;
    }
  }

  setItemSearch = (event: Event) => {
    const term = (event.target as HTMLInputElement).value;
    this.itemSearch = term;
    clearTimeout(this.itemSearchTimer);
    if (term.length < 2) {
      this.itemResults = [];
      return;
    }
    this.itemSearchTimer = setTimeout(() => {
      void this.runItemSearch(term);
    }, PICKER_DEBOUNCE_MS);
  };

  async runItemSearch(term: string) {
    this.isSearchingItems = true;
    try {
      const results = await searchItems(term);
      if (this.isGone) return;
      if (term === this.itemSearch) this.itemResults = results;
    } catch (err) {
      console.error('Error searching items:', err);
    } finally {
      if (!this.isGone) this.isSearchingItems = false;
    }
  }

  setCustomerSearchOpen = (open: boolean) => {
    this.customerSearchOpen = open;
  };

  setItemSearchOpen = (open: boolean) => {
    this.itemSearchOpen = open;
  };

  setPickupDatePickerOpen = (open: boolean) => {
    this.pickupDatePickerOpen = open;
  };

  setShowCancelDialog = (open: boolean) => {
    this.showCancelDialog = open;
  };

  setShowDeleteDialog = (open: boolean) => {
    this.showDeleteDialog = open;
  };

  setShowCustomerSheet = (open: boolean) => {
    this.showCustomerSheet = open;
  };

  itemThumbnailUrl = (item: Item) =>
    pb.files.getURL(item, item.images[0] ?? '', { thumb: '40x40f' });

  isItemSelected = (item: Item) =>
    this.selectedItems.some((selected) => selected.id === item.id);

  selectCustomer = (customer: Customer) => {
    this.selectedCustomer = customer;
    this.customerIid = customer.iid;
    this.markDirty();
    this.autofillCustomer();
    this.customerSearchOpen = false;
    this.customerSearch = '';
    this.customerResults = [];
  };

  handleAddItem = (item: Item) => {
    if (item.is_protected) {
      this.toast.error(
        'Dieser Artikel ist geschützt und kann nicht reserviert werden',
      );
      return;
    }

    if (this.isItemSelected(item)) {
      this.toast.warning('Dieser Artikel wurde bereits hinzugefügt');
      return;
    }

    this.selectedItems = [...this.selectedItems, item];
    this.markDirty();
    this.itemSearchOpen = false;
    this.itemSearch = '';
    this.itemResults = [];
  };

  handleRemoveItem = (itemId: string) => {
    this.selectedItems = this.selectedItems.filter(
      (item) => item.id !== itemId,
    );
    this.markDirty();
  };

  selectPickupDate = (date: unknown) => {
    if (date instanceof Date) {
      this.pickup = `${format(date, 'yyyy-MM-dd')}T${this.pickupTime}`;
      this.markDirty();
    }
    this.pickupDatePickerOpen = false;
  };

  setPickupTime = (event: Event) => {
    const currentDate = this.pickup
      ? this.pickup.slice(0, 10)
      : format(new Date(), 'yyyy-MM-dd');
    this.pickup = `${currentDate}T${(event.target as HTMLInputElement).value}`;
    this.markDirty();
  };

  openPickupDatePicker = () => {
    this.pickupDatePickerOpen = true;
  };

  submit = (event: Event) => {
    event.preventDefault();
    this.submitted = true;
    const values = this.values;
    this.errors = validateReservation(values);
    if (this.errors.customer_phone) {
      document.getElementById('customer_phone')?.focus();
    } else if (this.errors.customer_email) {
      document.getElementById('customer_email')?.focus();
    }
    if (Object.keys(this.errors).length > 0) return;
    void this.handleSave(values);
  };

  async handleSave(data: ReservationFormValues) {
    // Enter in a field submits even while the save button is disabled
    if (this.isSaving) return;
    this.isSaving = true;
    this.isLoading = true;
    try {
      const protectedItems = this.selectedItems.filter(
        (item) => item.is_protected,
      );
      if (protectedItems.length > 0) {
        const itemNames = protectedItems.map(itemLabel).join(', ');
        this.toast.error(
          `Folgende Artikel sind geschützt und können nicht reserviert werden: ${itemNames}`,
        );
        return;
      }

      const unavailableItems = this.selectedItems.filter(
        (item) =>
          item.status !== ItemStatus.InStock &&
          item.status !== ItemStatus.Reserved,
      );
      if (unavailableItems.length > 0) {
        const itemNames = unavailableItems.map(itemLabel).join(', ');
        this.toast.error(`Folgende Artikel sind nicht verfügbar: ${itemNames}`);
        return;
      }

      // customer_iid is a number field: 0 means none
      const formData: Partial<Reservation> = {
        customer_iid: data.is_new_customer ? 0 : (data.customer_iid ?? 0),
        customer_name: data.customer_name,
        customer_phone: formatPhoneNumber(data.customer_phone || ''),
        customer_email: data.customer_email ?? '',
        is_new_customer: data.is_new_customer,
        items: data.item_ids,
        pickup: fromLocalInput(data.pickup).toISOString(),
        comments: data.comments ?? '',
        done: data.done,
        on_premises: data.on_premises,
      };

      let savedReservation: Reservation;
      const reservation = this.args.reservation;
      if (this.isNewReservation) {
        savedReservation = await collections
          .reservations()
          .create<Reservation>(formData);
        this.toast.success('Reservierung erfolgreich erstellt');
      } else if (reservation) {
        savedReservation = await collections
          .reservations()
          .update<Reservation>(reservation.id, formData);
        this.toast.success('Reservierung erfolgreich aktualisiert');
      } else {
        return;
      }
      if (this.isGone) return;

      this.isDirty = false;
      this.args.onSave?.(savedReservation);
      this.args.onOpenChange(false);
    } catch (err) {
      console.error('Error saving reservation:', err);
      this.toast.error('Fehler beim Speichern der Reservierung');
    } finally {
      this.isSaving = false;
      if (!this.isGone) this.isLoading = false;
    }
  }

  handleSheetOpenChange = (open: boolean) => {
    if (!open && this.isDirty) {
      this.showCancelDialog = true;
    } else {
      this.args.onOpenChange(open);
    }
  };

  handleSheetKeydown = (event: KeyboardEvent) => {
    if (event.key === 'Escape') this.handleSheetOpenChange(false);
  };

  handleCancel = () => {
    this.handleSheetOpenChange(false);
  };

  handleConfirmCancel = () => {
    this.showCancelDialog = false;
    this.isDirty = false;
    this.args.onOpenChange(false);
  };

  openDeleteDialog = () => {
    this.showDeleteDialog = true;
  };

  closeCancelDialog = () => {
    this.showCancelDialog = false;
  };

  closeDeleteDialog = () => {
    this.showDeleteDialog = false;
  };

  handleDelete = async () => {
    const reservation = this.args.reservation;
    if (!reservation?.id) return;
    this.isLoading = true;
    try {
      await collections.reservations().delete(reservation.id);
      this.toast.success('Reservierung erfolgreich gelöscht');
      if (this.isGone) return;
      this.showDeleteDialog = false;
      this.isDirty = false;
      this.args.onSave?.(reservation);
      this.args.onOpenChange(false);
    } catch (err) {
      console.error('Error deleting reservation:', err);
      this.toast.error('Fehler beim Löschen der Reservierung');
    } finally {
      if (!this.isGone) this.isLoading = false;
    }
  };

  handleConvert = () => {
    if (this.args.reservation) {
      this.args.onConvertToRental?.(this.args.reservation);
    }
  };

  handleCreateCustomer = () => {
    const nameParts = this.customerName.trim().split(' ');
    this.newCustomerData = {
      firstname: nameParts[0] || '',
      lastname: nameParts.slice(1).join(' ') || '',
      email: this.customerEmail || undefined,
      phone: formatPhoneNumber(this.customerPhone || '') || undefined,
    };
    this.showCustomerSheet = true;
  };

  handleCustomerSaved = (savedCustomer: Customer) => {
    this.selectedCustomer = savedCustomer;
    this.customerIid = savedCustomer.iid;
    this.isNewCustomer = false;
    this.markDirty();
    this.autofillCustomer();

    this.toast.success(
      `Nutzer ${savedCustomer.firstname} ${savedCustomer.lastname} wurde erstellt`,
    );
  };

  <template>
    <Sheet @open={{@open}} @onOpenChange={{this.handleSheetOpenChange}}>
      <SheetContent
        @class="group/sheet w-full sm:max-w-4xl flex flex-col overflow-hidden"
        {{on "keydown" this.handleSheetKeydown}}
      >
        <SheetHeader @class="border-b pb-6 mb-6 px-6 shrink-0">
          <div class="flex items-start justify-between gap-4">
            <div class="flex-1 min-w-0">
              <div class="mb-2">
                <SheetTitle @class="text-2xl">
                  {{if
                    this.isNewReservation
                    "Neue Reservierung"
                    "Reservierung"
                  }}
                </SheetTitle>
              </div>
              {{#if (and (not this.isNewReservation) @reservation)}}
                {{#if @reservation}}
                  <div class="flex gap-2 text-sm text-muted-foreground">
                    <span>Abholung: {{formatDate @reservation.pickup}}</span>
                  </div>
                {{/if}}
              {{/if}}
            </div>
            {{#if @reservation}}
              <Badge
                @variant={{if @reservation.done "secondary" "default"}}
                @class="shrink-0"
              >
                {{if @reservation.done "Erledigt" "Offen"}}
              </Badge>
            {{/if}}
          </div>
        </SheetHeader>

        {{#if (and (not this.isNewReservation) @reservation.otp)}}
          <div
            class="mx-6 mb-6 bg-gradient-to-r from-primary/20 to-primary/5 border-2 border-primary/30 rounded-lg p-6 shadow-sm"
          >
            <div class="text-center">
              <p
                class="text-xs font-semibold text-primary uppercase tracking-wide mb-2"
              >
                Abholcode
              </p>
              <div class="bg-white rounded-lg px-6 py-4 inline-block shadow-sm">
                <p
                  class="text-5xl font-bold font-mono tracking-widest text-primary"
                >
                  {{@reservation.otp}}
                </p>
              </div>
              <p class="text-xs text-primary mt-3">
                Diesen Code mit der Email des Nutzers vergleichen
              </p>
            </div>
          </div>
        {{/if}}

        <div class="flex-1 overflow-y-auto">
          <form
            class="space-y-8 px-6"
            {{on "submit" this.submit}}
            {{this.syncForm @reservation @open}}
          >
            <div class="pt-4">
              <Button
                @type="button"
                @variant={{if this.isNewCustomer "default" "outline"}}
                @class="w-full h-auto py-3"
                {{on "click" this.toggleNewCustomer}}
              >
                <div class="flex items-center gap-2">
                  <div
                    class={{cn
                      "h-5 w-5 rounded border-2 flex items-center justify-center transition-colors"
                      (if
                        this.isNewCustomer
                        "bg-primary-foreground border-primary-foreground"
                        "border-current"
                      )
                    }}
                  >
                    {{#if this.isNewCustomer}}
                      <CheckIcon class="h-3 w-3 text-primary" />
                    {{/if}}
                  </div>
                  <span class="text-base font-medium">
                    Neuer Nutzer (noch nicht registriert)
                  </span>
                </div>
              </Button>
            </div>

            <section class="space-y-4">
              <div class="border-b pb-2 mb-4">
                <h3 class="font-semibold text-lg">Nutzer & Artikel</h3>
              </div>
              <div class="grid grid-cols-2 gap-4">
                <div class="space-y-4">
                  {{#unless this.isNewCustomer}}
                    <div>
                      <Label @for="reservation-customer">Bestehenden Nutzer
                        auswählen</Label>
                      <Popover
                        @open={{this.customerSearchOpen}}
                        @onOpenChange={{this.setCustomerSearchOpen}}
                      >
                        <PopoverTrigger @asChild={{true}} as |trigger|>
                          <Button
                            @variant="outline"
                            @class="w-full justify-between mt-1"
                            id="reservation-customer"
                            role="combobox"
                            aria-expanded={{if
                              this.customerSearchOpen
                              "true"
                              "false"
                            }}
                            {{trigger.modifiers}}
                          >
                            {{#if this.selectedCustomer}}
                              #{{pad4 this.selectedCustomer.iid}}
                              -
                              {{this.selectedCustomer.firstname}}
                              {{this.selectedCustomer.lastname}}
                            {{else}}
                              Nutzer auswählen...
                            {{/if}}
                            <ChevronsUpDownIcon
                              class="ml-2 h-4 w-4 shrink-0 opacity-50"
                            />
                          </Button>
                        </PopoverTrigger>
                        {{! w-max: Radix sizes w-full against a max-content wrapper }}
                        <PopoverContent @class="w-max p-0" @align="start">
                          <Command>
                            <CommandInput
                              @placeholder="Nutzer suchen (Name, Nr)..."
                              {{on "input" this.setCustomerSearch}}
                            />
                            <CommandList>
                              {{#if this.isSearchingCustomers}}
                                <div class="py-6 text-center text-sm">
                                  Suche...
                                </div>
                              {{else if this.customerResults.length}}
                                <SearchResultGroup
                                  @first={{this.firstCustomerId}}
                                  @search={{this.customerSearch}}
                                >
                                  {{#each
                                    this.customerResults key="id"
                                    as |customer|
                                  }}
                                    <SearchResultItem
                                      @value={{customer.id}}
                                      @onSelect={{fn
                                        this.selectCustomer
                                        customer
                                      }}
                                      @class="group"
                                    >
                                      <CheckIcon
                                        class={{cn
                                          "mr-2 h-4 w-4 group-aria-selected:text-white"
                                          (if
                                            (eq
                                              this.selectedCustomer.id
                                              customer.id
                                            )
                                            "opacity-100"
                                            "opacity-0"
                                          )
                                        }}
                                      />
                                      <span
                                        class="font-mono text-primary font-semibold mr-2 group-aria-selected:text-white"
                                      >
                                        #{{pad4 customer.iid}}
                                      </span>
                                      <span
                                        class="group-aria-selected:text-white"
                                      >
                                        {{customer.firstname}}
                                        {{customer.lastname}}
                                      </span>
                                      {{#if customer.email}}
                                        <span
                                          class="ml-2 text-muted-foreground text-xs group-aria-selected:text-white"
                                        >
                                          {{customer.email}}
                                        </span>
                                      {{/if}}
                                    </SearchResultItem>
                                  {{/each}}
                                </SearchResultGroup>
                              {{else if this.customerSearch.length}}
                                {{#if (eq this.customerSearch.length 1)}}
                                  <div
                                    class="py-6 text-center text-sm text-muted-foreground"
                                  >
                                    Tippen Sie, um zu suchen...
                                  </div>
                                {{else}}
                                  <CommandEmpty>
                                    Kein/e Nutzer:in gefunden.
                                  </CommandEmpty>
                                {{/if}}
                              {{else}}
                                <div
                                  class="py-6 text-center text-sm text-muted-foreground"
                                >
                                  Tippen Sie, um zu suchen...
                                </div>
                              {{/if}}
                            </CommandList>
                          </Command>
                        </PopoverContent>
                      </Popover>
                    </div>
                  {{/unless}}

                  {{#if (not this.isNewCustomer)}}
                    {{#if this.selectedCustomer}}
                      <div class="border rounded-lg p-4 bg-muted/50">
                        <div class="flex items-start justify-between">
                          <div class="flex-1">
                            <div class="flex items-baseline gap-2 mb-1">
                              <span
                                class="font-mono text-primary font-semibold text-lg"
                              >
                                #{{pad4 this.selectedCustomer.iid}}
                              </span>
                              <span class="font-semibold text-lg">
                                {{this.selectedCustomer.firstname}}
                                {{this.selectedCustomer.lastname}}
                              </span>
                            </div>
                            <div
                              class="space-y-1 text-sm text-muted-foreground"
                            >
                              {{#if this.selectedCustomer.email}}
                                <p>{{this.selectedCustomer.email}}</p>
                              {{/if}}
                              {{#if this.selectedCustomer.phone}}
                                <p>{{formatPhoneNumber
                                    this.selectedCustomer.phone
                                  }}</p>
                              {{/if}}
                              {{#if this.selectedCustomer.street}}
                                <p>
                                  {{this.selectedCustomer.street}},
                                  {{this.selectedCustomer.postal_code}}
                                  {{this.selectedCustomer.city}}
                                </p>
                              {{/if}}
                            </div>
                          </div>
                        </div>
                      </div>
                    {{/if}}
                  {{/if}}

                  <div>
                    <Label @for="customer_name">Name</Label>
                    <Input
                      @class="mt-1"
                      id="customer_name"
                      name="customer_name"
                      value={{this.customerName}}
                      readonly={{this.customerFieldsReadOnly}}
                      {{on "input" (fn this.setText "customerName")}}
                    />
                  </div>

                  <div class="grid grid-cols-2 gap-4">
                    <div>
                      <Label @for="customer_phone">Telefon</Label>
                      <Input
                        @class="mt-1"
                        id="customer_phone"
                        name="customer_phone"
                        value={{this.customerPhone}}
                        readonly={{this.customerFieldsReadOnly}}
                        aria-invalid={{if this.errors.customer_phone "true"}}
                        aria-describedby={{if
                          this.errors.customer_phone
                          "reservation-customer_phone-error"
                        }}
                        {{on "input" (fn this.setText "customerPhone")}}
                      />
                      {{#if this.errors.customer_phone}}
                        <p
                          id="reservation-customer_phone-error"
                          class="text-sm text-destructive mt-1"
                        >
                          {{this.errors.customer_phone}}
                        </p>
                      {{/if}}
                    </div>

                    <div>
                      <Label @for="customer_email">E-Mail</Label>
                      <Input
                        @type="email"
                        @class="mt-1"
                        id="customer_email"
                        name="customer_email"
                        value={{this.customerEmail}}
                        readonly={{this.customerFieldsReadOnly}}
                        aria-invalid={{if this.errors.customer_email "true"}}
                        aria-describedby={{if
                          this.errors.customer_email
                          "reservation-customer_email-error"
                        }}
                        {{on "input" (fn this.setText "customerEmail")}}
                      />
                      {{#if this.errors.customer_email}}
                        <p
                          id="reservation-customer_email-error"
                          class="text-sm text-destructive mt-1"
                        >
                          {{this.errors.customer_email}}
                        </p>
                      {{/if}}
                    </div>
                  </div>

                  {{#if this.isNewCustomer}}
                    <div class="pt-2">
                      <Button
                        @type="button"
                        @variant="secondary"
                        @class="w-full"
                        @disabled={{not this.customerName}}
                        {{on "click" this.handleCreateCustomer}}
                      >
                        <UserPlusIcon class="size-4 mr-2" />
                        Als neuen Nutzer anlegen
                      </Button>
                      <p class="text-xs text-muted-foreground mt-2 text-center">
                        Nutzerdaten in die Datenbank übernehmen
                      </p>
                    </div>
                  {{/if}}
                </div>

                <div class="space-y-4">
                  <div>
                    <Label @for="reservation-items">Artikel hinzufügen *</Label>
                    <Popover
                      @open={{this.itemSearchOpen}}
                      @onOpenChange={{this.setItemSearchOpen}}
                    >
                      <PopoverTrigger @asChild={{true}} as |trigger|>
                        <Button
                          @variant="outline"
                          @class="w-full justify-between mt-1"
                          id="reservation-items"
                          role="combobox"
                          aria-expanded={{if
                            this.itemSearchOpen
                            "true"
                            "false"
                          }}
                          aria-invalid={{if this.errors.item_ids "true"}}
                          aria-describedby={{if
                            this.errors.item_ids
                            "reservation-item_ids-error"
                          }}
                          {{trigger.modifiers}}
                        >
                          <span class="flex items-center gap-2">
                            <PlusIcon class="h-4 w-4" />
                            Artikel hinzufügen...
                          </span>
                          <ChevronsUpDownIcon
                            class="ml-2 h-4 w-4 shrink-0 opacity-50"
                          />
                        </Button>
                      </PopoverTrigger>
                      {{! w-max: Radix sizes w-full against a max-content wrapper }}
                      <PopoverContent @class="w-max p-0" @align="start">
                        <Command>
                          <CommandInput
                            @placeholder="Gegenstand suchen (Name, Nr, Marke)..."
                            {{on "input" this.setItemSearch}}
                          />
                          <CommandList>
                            {{#if this.isSearchingItems}}
                              <div class="py-6 text-center text-sm">
                                Suche...
                              </div>
                            {{else if this.itemResults.length}}
                              <SearchResultGroup
                                @first={{this.firstItemId}}
                                @search={{this.itemSearch}}
                              >
                                {{#each this.itemResults key="id" as |item|}}
                                  <SearchResultItem
                                    @value={{item.id}}
                                    @onSelect={{fn this.handleAddItem item}}
                                    @disabled={{this.isItemSelected item}}
                                    @class="group"
                                  >
                                    <CheckIcon
                                      class={{cn
                                        "mr-2 h-4 w-4 group-aria-selected:text-white"
                                        (if
                                          (this.isItemSelected item)
                                          "opacity-100"
                                          "opacity-0"
                                        )
                                      }}
                                    />
                                    <div
                                      class="mr-2 w-10 h-10 shrink-0 overflow-hidden border border-border bg-muted"
                                    >
                                      {{#if item.images.length}}
                                        <img
                                          src={{this.itemThumbnailUrl item}}
                                          alt=""
                                          class="w-full h-full object-cover"
                                          loading="lazy"
                                          decoding="async"
                                          width="40"
                                          height="40"
                                        />
                                      {{/if}}
                                    </div>

                                    <FormattedId
                                      @id={{item.iid}}
                                      @size="md"
                                      @class="mr-2"
                                    />
                                    <span
                                      class="flex-1 group-aria-selected:text-white"
                                    >
                                      {{item.name}}
                                    </span>
                                    <span
                                      class="text-muted-foreground text-xs ml-2 group-aria-selected:text-white"
                                    >
                                      {{formatCurrency item.deposit}}
                                    </span>
                                  </SearchResultItem>
                                {{/each}}
                              </SearchResultGroup>
                            {{else if this.itemSearch.length}}
                              {{#if (eq this.itemSearch.length 1)}}
                                <div
                                  class="py-6 text-center text-sm text-muted-foreground"
                                >
                                  Tippen Sie, um zu suchen...
                                </div>
                              {{else}}
                                <CommandEmpty>
                                  Kein Gegenstand gefunden.
                                </CommandEmpty>
                              {{/if}}
                            {{else}}
                              <div
                                class="py-6 text-center text-sm text-muted-foreground"
                              >
                                Tippen Sie, um zu suchen...
                              </div>
                            {{/if}}
                          </CommandList>
                        </Command>
                      </PopoverContent>
                    </Popover>
                    {{#if this.errors.item_ids}}
                      <p
                        id="reservation-item_ids-error"
                        class="text-sm text-destructive mt-1"
                      >
                        {{this.errors.item_ids}}
                      </p>
                    {{/if}}
                  </div>

                  {{#if this.selectedItems.length}}
                    <div class="space-y-2">
                      {{#each this.selectedItems key="id" as |item|}}
                        <div
                          class="border rounded-lg p-3 bg-muted/50 flex items-start justify-between gap-3"
                        >
                          <div class="flex-1 min-w-0">
                            <div class="flex items-baseline gap-2 mb-1">
                              <FormattedId
                                @id={{item.iid}}
                                @size="md"
                                @class="mr-2"
                              />
                              <span class="font-semibold truncate">
                                {{item.name}}
                              </span>
                            </div>
                            <div
                              class="flex gap-3 text-xs text-muted-foreground"
                            >
                              {{#if item.brand}}
                                <span>Marke: {{item.brand}}</span>
                              {{/if}}
                              {{#if item.model}}
                                <span>Modell: {{item.model}}</span>
                              {{/if}}
                              <span class="font-medium text-foreground">
                                {{formatCurrency item.deposit}}
                              </span>
                            </div>
                          </div>
                          <div
                            class="w-10 h-10 shrink-0 overflow-hidden border border-border bg-muted"
                          >
                            {{#if item.images.length}}
                              <img
                                src={{this.itemThumbnailUrl item}}
                                alt=""
                                class="w-full h-full object-cover"
                                loading="lazy"
                                decoding="async"
                                width="40"
                                height="40"
                              />
                            {{/if}}
                          </div>
                          <Button
                            @type="button"
                            @variant="ghost"
                            @size="sm"
                            @class="shrink-0 h-8 w-8 p-0"
                            title="Entfernen"
                            {{on "click" (fn this.handleRemoveItem item.id)}}
                          >
                            <XIcon class="h-4 w-4" />
                          </Button>
                        </div>
                      {{/each}}
                    </div>
                  {{/if}}
                </div>
              </div>
            </section>

            <section class="space-y-4">
              <div class="border-b pb-2 mb-4">
                <h3 class="font-semibold text-lg">
                  Reservierungsdetails
                </h3>
              </div>
              <div class="space-y-4">
                <div>
                  <Label @for="pickup_date">Abholung (Datum & Zeit) *</Label>
                  <div class="flex gap-2 mt-1">
                    <div class="relative flex-1">
                      <Input
                        @class="bg-background pr-10 cursor-pointer"
                        id="pickup_date"
                        value={{this.pickupDateLabel}}
                        placeholder="Datum auswählen..."
                        readonly
                        {{on "click" this.openPickupDatePicker}}
                      />
                      <Popover
                        @open={{this.pickupDatePickerOpen}}
                        @onOpenChange={{this.setPickupDatePickerOpen}}
                      >
                        <PopoverTrigger @asChild={{true}} as |trigger|>
                          <Button
                            @type="button"
                            @variant="ghost"
                            @class="absolute top-1/2 right-2 size-6 -translate-y-1/2"
                            {{trigger.modifiers}}
                          >
                            <CalendarIcon class="size-3.5" />
                            <span class="sr-only">Datum auswählen</span>
                          </Button>
                        </PopoverTrigger>
                        <PopoverContent
                          @class="w-auto overflow-hidden p-0"
                          @align="end"
                          @sideOffset={{10}}
                        >
                          <Calendar
                            @mode="single"
                            @selected={{this.pickupDate}}
                            @captionLayout="dropdown"
                            @startMonth={{START_MONTH}}
                            @endMonth={{END_MONTH}}
                            @onSelect={{this.selectPickupDate}}
                          />
                        </PopoverContent>
                      </Popover>
                    </div>
                    <Input
                      @type="time"
                      @class="w-24"
                      id="pickup_time"
                      aria-label="Abholzeit"
                      value={{this.pickupTime}}
                      {{on "input" this.setPickupTime}}
                    />
                  </div>
                </div>

                <div>
                  <Label @for="comments">Kommentar</Label>
                  <Textarea
                    @class="mt-1"
                    id="comments"
                    name="comments"
                    rows="3"
                    value={{this.comments}}
                    {{on "input" (fn this.setText "comments")}}
                  />
                </div>

                <div class="flex items-center gap-2">
                  <input
                    id="done"
                    name="done"
                    type="checkbox"
                    checked={{this.done}}
                    {{on "change" (fn this.setChecked "done")}}
                  />
                  <Label @for="done" @class="cursor-pointer">
                    Reservierung erledigt
                  </Label>
                </div>

                <div class="flex items-center gap-2">
                  <input
                    id="on_premises"
                    name="on_premises"
                    type="checkbox"
                    checked={{this.onPremises}}
                    {{on "change" (fn this.setChecked "onPremises")}}
                  />
                  <Label @for="on_premises" @class="cursor-pointer">
                    Abholung vor Ort
                  </Label>
                </div>
              </div>
            </section>
          </form>
        </div>

        <SheetFooter @class="border-t pt-4 px-6 shrink-0 bg-background">
          <div class="flex justify-between w-full gap-2">
            <div class="flex gap-2">
              <Button
                @type="button"
                @variant="outline"
                @disabled={{this.isLoading}}
                {{on "click" this.handleCancel}}
              >
                <XIcon class="size-4 mr-2" />
                Abbrechen
              </Button>
              {{#unless this.isNewReservation}}
                <Button
                  @type="button"
                  @variant="destructive"
                  @disabled={{this.isLoading}}
                  {{on "click" this.openDeleteDialog}}
                >
                  <Trash2Icon class="size-4 mr-2" />
                  Löschen
                </Button>
              {{/unless}}
            </div>
            <div class="flex gap-2">
              {{#if
                (and
                  (not this.isNewReservation) @reservation @onConvertToRental
                )
              }}
                <Button
                  @type="button"
                  @variant="secondary"
                  @disabled={{this.isLoading}}
                  {{on "click" this.handleConvert}}
                >
                  <ArrowRightIcon class="size-4 mr-2" />
                  In Ausleihe umwandeln
                </Button>
              {{/if}}
              <Button
                @type="submit"
                @disabled={{this.isLoading}}
                {{on "click" this.submit}}
              >
                <SaveIcon class="size-4 mr-2" />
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
            @content={{DOCUMENTATION.reservationForm}}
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
          <Button @variant="outline" {{on "click" this.closeCancelDialog}}>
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
          <DialogTitle>Reservierung löschen?</DialogTitle>
          <DialogDescription>
            Möchten Sie diese Reservierung wirklich löschen? Diese Aktion kann
            nicht rückgängig gemacht werden.
          </DialogDescription>
        </DialogHeader>
        <DialogFooter>
          <Button
            @variant="outline"
            @disabled={{this.isLoading}}
            {{on "click" this.closeDeleteDialog}}
          >
            Abbrechen
          </Button>
          <Button
            @variant="destructive"
            @disabled={{this.isLoading}}
            {{on "click" this.handleDelete}}
          >
            {{if this.isLoading "Wird gelöscht..." "Löschen"}}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>

    <CustomerDetailSheet
      @customer={{this.customerSheetRecord}}
      @open={{this.showCustomerSheet}}
      @onOpenChange={{this.setShowCustomerSheet}}
      @onSave={{this.handleCustomerSaved}}
    />
  </template>

  get customerSheetRecord() {
    return this.newCustomerData as Customer | null;
  }
}

export { ReservationDetailSheet };
