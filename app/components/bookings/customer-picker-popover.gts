/**
 * Customer picker popover for creating bookings after drag selection
 * Positioned at the mouse-up location
 */

import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { service } from '@ember/service';
import { htmlSafe } from '@ember/template';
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
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import {
  Popover,
  PopoverContent,
  PopoverTrigger,
} from '@/components/ui/popover';
import {
  COMMAND_GROUP_CLASS,
  searchCustomers,
  selectFirstItem,
} from '@/lib/bookings/customer-search';

import type DbService from '@/services/db';
import type { Customer } from '@/types';

import UserIcon from '~icons/lucide/user';

type OnSelect = (
  customer: Customer | null,
  manualName?: string,
  quantity?: number,
) => void;

interface CustomerPickerPopoverSignature {
  Args: {
    open: boolean;
    onOpenChange: (open: boolean) => void;
    /** Anchor position (x, y) in viewport coordinates */
    anchorPosition: { x: number; y: number } | null;
    onSelect: OnSelect;
    /** When set, shows a quantity picker for collapsed (high-copy) items */
    maxCopies?: number;
  };
}

interface PickerBodySignature {
  Args: {
    onOpenChange: (open: boolean) => void;
    onSelect: OnSelect;
    maxCopies?: number;
  };
}

const paddedIid = (customer: Customer) => String(customer.iid).padStart(4, '0');

// Rendered only while the popover is open, so its state starts empty on each open
class PickerBody extends Component<PickerBodySignature> {
  @service declare db: DbService;

  @tracked search = '';
  @tracked manualName = '';
  @tracked quantity = 1;
  isSearching = false;

  get results() {
    return this.search.length < 2
      ? []
      : searchCustomers(this.db.customers, this.search);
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

  get selectedQuantity() {
    return this.args.maxCopies ? this.quantity : undefined;
  }

  setSearch = (e: Event) => {
    this.search = (e.target as HTMLInputElement).value;
  };

  setManualName = (e: Event) => {
    this.manualName = (e.target as HTMLInputElement).value;
  };

  setQuantity = (e: Event) => {
    const input = e.target as HTMLInputElement;
    this.quantity = Math.max(
      1,
      Math.min(this.args.maxCopies!, parseInt(input.value) || 1),
    );
    input.value = String(this.quantity);
  };

  handleSelectCustomer = (customer: Customer) => {
    this.args.onSelect(customer, undefined, this.selectedQuantity);
    this.args.onOpenChange(false);
  };

  handleManualSubmit = () => {
    if (this.manualName.trim()) {
      this.args.onSelect(null, this.manualName.trim(), this.selectedQuantity);
      this.args.onOpenChange(false);
    }
  };

  handleManualKeydown = (e: KeyboardEvent) => {
    if (e.key === 'Enter') {
      e.preventDefault();
      // Command's keydown handler would also select the marked customer
      e.stopPropagation();
      this.handleManualSubmit();
    }
  };

  <template>
    <Command>
      {{#if @maxCopies}}
        <div class="p-3 border-b space-y-1.5">
          <Label @class="text-xs font-medium">Anzahl</Label>
          <div class="flex items-center gap-2">
            <Input
              @type="number"
              @class="h-8 w-20 text-sm"
              min="1"
              max={{@maxCopies}}
              value={{this.quantity}}
              {{on "input" this.setQuantity}}
            />
            <span class="text-xs text-muted-foreground">
              von
              {{@maxCopies}}
            </span>
          </div>
        </div>
      {{/if}}
      <CommandInput
        @placeholder="Nutzer:in suchen (Name, Nr)..."
        {{on "input" this.setSearch}}
      />
      <CommandList>
        {{#if this.isSearching}}
          <div class="py-6 text-center text-sm">Suche...</div>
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
          <div class="py-6 text-center text-sm text-muted-foreground">
            Tippen Sie, um zu suchen...
          </div>
        {{/if}}
        {{! cmdk renders its separator only while the search is empty }}
        {{#unless this.search}}
          <div class="bg-border -mx-1 h-px" data-slot="command-separator"></div>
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
              @size="sm"
              @variant="outline"
              @class="h-8"
              @disabled={{this.manualNameEmpty}}
              {{on "click" this.handleManualSubmit}}
            >
              <UserIcon class="h-3 w-3 mr-1" />
              OK
            </Button>
          </div>
        </div>
      </CommandList>
    </Command>
  </template>
}

class CustomerPickerPopover extends Component<CustomerPickerPopoverSignature> {
  get anchorStyle() {
    const { x = 0, y = 0 } = this.args.anchorPosition ?? {};
    return htmlSafe(`left: ${x}px; top: ${y}px`);
  }

  closeOnEscape = (event: KeyboardEvent) => {
    if (event.key === 'Escape') this.args.onOpenChange(false);
  };

  <template>
    <Popover @open={{@open}} @onOpenChange={{@onOpenChange}}>
      {{! PopoverAnchor does not register its element; the content is positioned against the trigger element }}
      <PopoverTrigger @asChild={{true}} as |anchor|>
        <div
          class="fixed pointer-events-none w-0 h-0"
          style={{this.anchorStyle}}
          {{anchor.modifiers}}
        ></div>
      </PopoverTrigger>
      <PopoverContent
        @class="w-80 p-0"
        @side="right"
        @align="start"
        @sideOffset={{8}}
        {{on "keydown" this.closeOnEscape}}
      >
        <PickerBody
          @onOpenChange={{@onOpenChange}}
          @onSelect={{@onSelect}}
          @maxCopies={{@maxCopies}}
        />
      </PopoverContent>
    </Popover>
  </template>
}

export { CustomerPickerPopover };
