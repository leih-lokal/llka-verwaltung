import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { array, fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { service } from '@ember/service';
import { Button } from '@/components/ui/button';
import {
  Command,
  CommandEmpty,
  CommandGroup,
  CommandInput,
  CommandItem,
  CommandList,
} from '@/components/ui/command';
import {
  Popover,
  PopoverContent,
  PopoverTrigger,
} from '@/components/ui/popover';
import { cn } from '@/lib/utils';
import type DbService from '@/services/db';
import type { Customer } from '@/types';
import CheckIcon from '~icons/lucide/check';
import ChevronsUpDownIcon from '~icons/lucide/chevrons-up-down';

export const padIid = (iid: number) => String(iid).padStart(4, '0');

const contains = (value: string | undefined, term: string) =>
  (value ?? '').toLowerCase().includes(term.toLowerCase());

/** In-memory version of buildCustomerSearchFilter (lib/filters/filter-utils.ts). */
export function searchCustomers(customers: Customer[], term: string) {
  if (/^\d+$/.test(term)) {
    const iid = parseInt(term, 10);
    return customers
      .filter((customer) => customer.iid === iid)
      .sort((a, b) => a.iid - b.iid);
  }

  const trimmed = term.trim();
  const [first = '', ...rest] = trimmed.split(/\s+/);
  const last = rest.join(' ');

  return customers
    .filter(
      (customer) =>
        (trimmed.includes(' ') &&
          ((contains(customer.firstname, first) &&
            contains(customer.lastname, last)) ||
            (contains(customer.firstname, last) &&
              contains(customer.lastname, first)))) ||
        contains(customer.firstname, trimmed) ||
        contains(customer.lastname, trimmed),
    )
    .sort(
      (a, b) =>
        a.lastname.localeCompare(b.lastname) ||
        a.firstname.localeCompare(b.firstname),
    );
}

interface CustomerPickerSignature {
  Args: {
    selected: Customer | null;
    onSelect: (customer: Customer) => void;
    invalid?: boolean;
    errorId?: string;
  };
}

class CustomerPicker extends Component<CustomerPickerSignature> {
  @service declare db: DbService;

  @tracked open = false;
  @tracked search = '';
  isSearching = false;

  get results() {
    if (this.search.length < 2) return [];
    return searchCustomers(this.db.customers, this.search).slice(0, 20);
  }

  get searched() {
    return this.search.length >= 2;
  }

  setOpen = (open: boolean) => {
    this.open = open;
  };

  setSearch = (event: Event) => {
    this.search = (event.target as HTMLInputElement).value;
  };

  select = (customer: Customer) => {
    this.open = false;
    this.search = '';
    this.args.onSelect(customer);
  };

  closeOnEscape = (event: KeyboardEvent) => {
    if (event.key !== 'Escape') return;
    event.stopPropagation();
    this.open = false;
  };

  isSelected = (customer: Customer) => this.args.selected?.id === customer.id;

  <template>
    <Popover @open={{this.open}} @onOpenChange={{this.setOpen}}>
      <PopoverTrigger @asChild={{true}} as |trigger|>
        <Button
          id="customer"
          @variant="outline"
          role="combobox"
          aria-expanded={{if this.open "true" "false"}}
          aria-invalid={{if @invalid "true"}}
          aria-describedby={{if @invalid @errorId}}
          @class="w-full justify-between mt-1"
          {{trigger.modifiers}}
        >
          {{#if @selected}}
            #{{padIid @selected.iid}}
            -
            {{@selected.firstname}}
            {{@selected.lastname}}
          {{else}}
            Nutzer:in auswählen...
          {{/if}}
          <ChevronsUpDownIcon class="ml-2 h-4 w-4 shrink-0 opacity-50" />
        </Button>
      </PopoverTrigger>
      {{! max-w-max: a fixed element's w-full is the viewport width }}
      <PopoverContent
        @class="w-full max-w-max p-0"
        @align="start"
        {{on "keydown" this.closeOnEscape}}
      >
        <Command>
          <CommandInput
            @placeholder="Nutzer:in suchen (Name, Nr)..."
            {{on "input" this.setSearch}}
          />
          <CommandList>
            {{#if this.isSearching}}
              <div class="py-6 text-center text-sm">Suche...</div>
            {{else if this.results.length}}
              <CommandGroup>
                {{#each this.results key="id" as |customer|}}
                  {{! keywords hold the search term: the command must not filter }}
                  <CommandItem
                    @value={{customer.id}}
                    @keywords={{array this.search}}
                    @onSelect={{fn this.select customer}}
                    @class="group"
                  >
                    <CheckIcon
                      class={{cn
                        "mr-2 h-4 w-4 group-aria-selected:text-white"
                        (if
                          (this.isSelected customer) "opacity-100" "opacity-0"
                        )
                      }}
                    />
                    <span
                      class="font-mono text-primary font-semibold mr-2 group-aria-selected:text-white"
                    >
                      #{{padIid customer.iid}}
                    </span>
                    <span
                      class="group-aria-selected:text-white"
                    >{{customer.firstname}}
                      {{customer.lastname}}</span>
                    {{#if customer.email}}
                      <span
                        class="ml-2 text-muted-foreground text-xs group-aria-selected:text-white"
                      >
                        {{customer.email}}
                      </span>
                    {{/if}}
                  </CommandItem>
                {{/each}}
              </CommandGroup>
            {{else if this.searched}}
              <CommandEmpty>Kein/e Nutzer:in gefunden.</CommandEmpty>
            {{else}}
              <div class="py-6 text-center text-sm text-muted-foreground">
                Tippen Sie, um zu suchen...
              </div>
            {{/if}}
          </CommandList>
        </Command>
      </PopoverContent>
    </Popover>
  </template>
}

export { CustomerPicker };
