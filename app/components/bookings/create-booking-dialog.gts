/**
 * Dialog for creating a new booking via a form
 * Alternative to the drag-based creation flow; handles cross-month date ranges
 */

import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { service } from '@ember/service';
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';

import { Button } from '@/components/ui/button';
import {
  Command,
  CommandEmpty,
  CommandInput,
  CommandItem,
  CommandList,
} from '@/components/ui/command';
import {
  Dialog,
  DialogContent,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select';
import { Textarea } from '@/components/ui/textarea';
import { BookingConflictError, createBookings } from '@/lib/api/bookings';
import {
  COMMAND_GROUP_CLASS,
  CustomerSearch,
  selectFirstItem,
} from '@/lib/bookings/customer-search';
import { BookingStatus } from '@/types';

import type { TOC } from '@ember/component/template-only';
import type ToastService from '@/services/toast';
import type { Customer, Item } from '@/types';

import UserIcon from '~icons/lucide/user';

interface CreateBookingDialogSignature {
  Args: {
    open: boolean;
    onOpenChange: (open: boolean) => void;
    /** Protected items */
    items: Item[];
    onCreated: () => void;
  };
}

type FormSignature = {
  Args: Omit<CreateBookingDialogSignature['Args'], 'open'>;
};

type Field = 'item' | 'customer_name' | 'start_date' | 'end_date';

const paddedIid = (record: { iid: number }) =>
  String(record.iid).padStart(4, '0');

// Rendered only while the dialog is open, so its state starts empty on each open
class CreateBookingForm extends Component<FormSignature> {
  @service declare toast: ToastService;

  @tracked selectedItemId = '';
  @tracked startDate = '';
  @tracked endDate = '';
  @tracked notes = '';
  @tracked quantity = 1;

  customers = new CustomerSearch(this);
  @tracked customerId = '';
  @tracked customerName = '';
  @tracked customerPhone = '';
  @tracked customerEmail = '';
  @tracked manualName = '';

  @tracked isCreating = false;
  @tracked errors: Partial<Record<Field, string>> = {};

  get selectedItem() {
    return this.args.items.find((i) => i.id === this.selectedItemId) ?? null;
  }

  get isMultiCopy() {
    return !!this.selectedItem && this.selectedItem.copies > 1;
  }

  get search() {
    return this.customers.term;
  }

  get results() {
    return this.customers.results;
  }

  get isSearching() {
    return this.customers.isSearching;
  }

  get notFound() {
    return this.results.length === 0 && this.search.length >= 2;
  }

  // Command hides items whose value or keywords do not contain the search term
  get keywords() {
    return [this.search];
  }

  get manualNameEmpty() {
    return !this.manualName.trim();
  }

  clearError(field: Field) {
    this.errors = { ...this.errors, [field]: '' };
  }

  handleItemChange = (itemId: string) => {
    this.selectedItemId = itemId;
    this.quantity = 1;
    this.clearError('item');
  };

  setStartDate = (e: Event) => {
    this.startDate = (e.target as HTMLInputElement).value;
    this.clearError('start_date');
  };

  setEndDate = (e: Event) => {
    this.endDate = (e.target as HTMLInputElement).value;
    this.clearError('end_date');
  };

  setSearch = (e: Event) => {
    this.customers.setTerm((e.target as HTMLInputElement).value);
  };

  setManualName = (e: Event) => {
    this.manualName = (e.target as HTMLInputElement).value;
  };

  setNotes = (e: Event) => {
    this.notes = (e.target as HTMLTextAreaElement).value;
  };

  setQuantity = (e: Event) => {
    const input = e.target as HTMLInputElement;
    this.quantity = Math.max(
      1,
      Math.min(this.selectedItem!.copies, parseInt(input.value) || 1),
    );
    input.value = String(this.quantity);
  };

  handleSelectCustomer = (customer: Customer) => {
    this.customerId = customer.id;
    this.customerName = `${customer.firstname} ${customer.lastname}`;
    this.customerPhone = customer.phone || '';
    this.customerEmail = customer.email || '';
    this.manualName = '';
    this.customers.setTerm('');
    this.clearError('customer_name');
  };

  handleManualNameConfirm = () => {
    if (this.manualName.trim()) {
      this.customerId = '';
      this.customerName = this.manualName.trim();
      this.customerPhone = '';
      this.customerEmail = '';
      this.clearError('customer_name');
    }
  };

  handleManualKeydown = (e: KeyboardEvent) => {
    if (e.key === 'Enter') {
      e.preventDefault();
      // Command's keydown handler would also select the marked customer
      e.stopPropagation();
      this.handleManualNameConfirm();
    }
  };

  resetCustomer = () => {
    this.customerId = '';
    this.customerName = '';
  };

  cancel = () => this.args.onOpenChange(false);

  validate(): Partial<Record<Field, string>> {
    const errors: Partial<Record<Field, string>> = {};
    if (!this.selectedItemId) errors.item = 'Gegenstand ist erforderlich';
    if (!this.customerName) errors.customer_name = 'Name ist erforderlich';
    if (!this.startDate) errors.start_date = 'Startdatum ist erforderlich';
    if (!this.endDate) errors.end_date = 'Enddatum ist erforderlich';
    if (Object.keys(errors).length === 0 && this.startDate >= this.endDate) {
      errors.end_date = 'Startdatum muss vor dem Enddatum liegen';
    }
    return errors;
  }

  handleSubmit = async (e: Event) => {
    e.preventDefault();

    const errors = this.validate();
    if (Object.keys(errors).length > 0) {
      this.errors = errors;
      return;
    }

    this.isCreating = true;
    try {
      const count = this.isMultiCopy ? this.quantity : 1;

      await createBookings(
        {
          item: this.selectedItemId,
          customer: this.customerId || '',
          customer_name: this.customerName,
          customer_phone: this.customerPhone,
          customer_email: this.customerEmail,
          start_date: `${this.startDate} 00:00:00.000Z`,
          end_date: `${this.endDate} 00:00:00.000Z`,
          status: BookingStatus.Reserved,
          notes: this.notes || '',
        },
        count,
        this.selectedItem?.copies,
      );
      if (isDestroying(this) || isDestroyed(this)) return;

      this.toast.success(
        count > 1 ? `${count} Buchungen erstellt` : 'Buchung erstellt',
      );
      this.args.onCreated();
      this.args.onOpenChange(false);
    } catch (err) {
      if (!(err instanceof BookingConflictError)) {
        console.error('Error creating booking:', err);
      }
      const message =
        (err instanceof Error ? err.message : null) ||
        'Fehler beim Erstellen der Buchung';
      this.toast.error(message);
    } finally {
      if (!isDestroying(this) && !isDestroyed(this)) this.isCreating = false;
    }
  };

  <template>
    <form class="space-y-4" {{on "submit" this.handleSubmit}}>
      <div class="space-y-2">
        <Label @for="item-select">Gegenstand *</Label>
        <Select
          @value={{this.selectedItemId}}
          @onValueChange={{this.handleItemChange}}
        >
          <SelectTrigger id="item-select">
            <SelectValue>
              {{#if this.selectedItem}}
                <span class="font-mono text-primary font-semibold mr-2">
                  #{{paddedIid this.selectedItem}}
                </span>
                {{this.selectedItem.name}}
              {{else}}
                Gegenstand auswählen...
              {{/if}}
            </SelectValue>
          </SelectTrigger>
          <SelectContent>
            {{#each @items key="id" as |item|}}
              <SelectItem @value={{item.id}}>
                <span class="font-mono text-primary font-semibold mr-2">
                  #{{paddedIid item}}
                </span>
                {{item.name}}
              </SelectItem>
            {{/each}}
          </SelectContent>
        </Select>
        {{#if this.errors.item}}
          <p class="text-xs text-destructive">{{this.errors.item}}</p>
        {{/if}}
      </div>

      <div class="grid grid-cols-2 gap-3">
        <div class="space-y-2">
          <Label @for="start-date">Startdatum *</Label>
          <Input
            @type="date"
            id="start-date"
            value={{this.startDate}}
            {{on "input" this.setStartDate}}
          />
          {{#if this.errors.start_date}}
            <p class="text-xs text-destructive">{{this.errors.start_date}}</p>
          {{/if}}
        </div>
        <div class="space-y-2">
          <Label @for="end-date">Enddatum *</Label>
          <Input
            @type="date"
            id="end-date"
            value={{this.endDate}}
            {{on "input" this.setEndDate}}
          />
          {{#if this.errors.end_date}}
            <p class="text-xs text-destructive">{{this.errors.end_date}}</p>
          {{/if}}
        </div>
      </div>

      <div class="space-y-2">
        <Label>Nutzer:in *</Label>
        {{#if this.customerName}}
          <div
            class="flex items-center justify-between rounded-md border px-3 py-2 text-sm"
          >
            <span>{{this.customerName}}</span>
            <button
              type="button"
              class="text-muted-foreground hover:text-foreground text-xs"
              {{on "click" this.resetCustomer}}
            >
              ändern
            </button>
          </div>
        {{else}}
          <div class="rounded-md border">
            <Command>
              <CommandInput
                @placeholder="Nutzer:in suchen (Name, Nr)..."
                {{on "input" this.setSearch}}
              />
              <CommandList>
                {{#if this.isSearching}}
                  <div class="py-4 text-center text-sm">Suche...</div>
                {{else if this.notFound}}
                  <CommandEmpty>Kein/e Nutzer:in gefunden.</CommandEmpty>
                {{else if this.results.length}}
                  <div
                    class={{COMMAND_GROUP_CLASS}}
                    data-slot="command-group"
                    {{selectFirstItem this.results}}
                  ><div data-cmdk-group-heading>Nutzer:innen</div>
                    {{#each this.results key="id" as |customer|}}
                      <CommandItem
                        @value={{customer.id}}
                        @keywords={{this.keywords}}
                        @onSelect={{fn this.handleSelectCustomer customer}}
                        @class="group"
                      >
                        <span
                          class="font-mono text-primary font-semibold mr-2 group-aria-selected:text-white"
                        >
                          #{{paddedIid customer}}
                        </span>
                        <span class="group-aria-selected:text-white">
                          {{customer.firstname}}
                          {{customer.lastname}}
                        </span>
                      </CommandItem>
                    {{/each}}
                  </div>
                {{else}}
                  <div class="py-4 text-center text-sm text-muted-foreground">
                    Tippen Sie, um zu suchen...
                  </div>
                {{/if}}
                {{! cmdk renders its separator only while the search is empty }}
                {{#unless this.search}}
                  <div
                    class="bg-border -mx-1 h-px"
                    data-slot="command-separator"
                  ></div>
                {{/unless}}
                <div class="p-2 space-y-2">
                  <Label @class="text-xs text-muted-foreground">
                    Oder Name manuell eingeben:
                  </Label>
                  <div class="flex gap-2">
                    <Input
                      @class="h-8 text-sm"
                      placeholder="Name..."
                      value={{this.manualName}}
                      {{on "input" this.setManualName}}
                      {{on "keydown" this.handleManualKeydown}}
                    />
                    <Button
                      @type="button"
                      @size="sm"
                      @variant="outline"
                      @class="h-8"
                      @disabled={{this.manualNameEmpty}}
                      {{on "click" this.handleManualNameConfirm}}
                    >
                      <UserIcon class="h-3 w-3 mr-1" />
                      OK
                    </Button>
                  </div>
                </div>
              </CommandList>
            </Command>
          </div>
        {{/if}}
        {{#if this.errors.customer_name}}
          <p class="text-xs text-destructive">{{this.errors.customer_name}}</p>
        {{/if}}
      </div>

      {{#if this.isMultiCopy}}
        <div class="space-y-2">
          <Label @for="quantity">Anzahl</Label>
          <div class="flex items-center gap-2">
            <Input
              @type="number"
              @class="w-20"
              id="quantity"
              min="1"
              max={{this.selectedItem.copies}}
              value={{this.quantity}}
              {{on "input" this.setQuantity}}
            />
            <span class="text-sm text-muted-foreground">
              von
              {{this.selectedItem.copies}}
            </span>
          </div>
        </div>
      {{/if}}

      <div class="space-y-2">
        <Label @for="notes">Notizen</Label>
        <Textarea
          id="notes"
          placeholder="Interne Notizen..."
          rows="3"
          value={{this.notes}}
          {{on "input" this.setNotes}}
        />
      </div>

      <DialogFooter>
        <Button
          @type="button"
          @variant="outline"
          @disabled={{this.isCreating}}
          {{on "click" this.cancel}}
        >
          Abbrechen
        </Button>
        <Button @type="submit" @disabled={{this.isCreating}}>
          {{if this.isCreating "Erstelle..." "Erstellen"}}
        </Button>
      </DialogFooter>
    </form>
  </template>
}

const CreateBookingDialog: TOC<CreateBookingDialogSignature> = <template>
  <Dialog @open={{@open}} @onOpenChange={{@onOpenChange}}>
    <DialogContent @class="sm:max-w-md">
      <DialogHeader>
        <DialogTitle>Neue Buchung</DialogTitle>
      </DialogHeader>

      <CreateBookingForm
        @onOpenChange={{@onOpenChange}}
        @items={{@items}}
        @onCreated={{@onCreated}}
      />
    </DialogContent>
  </Dialog>
</template>;

export { CreateBookingDialog };
