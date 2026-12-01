import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { array, fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { isDestroyed, isDestroying } from '@ember/destroyable';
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
import { buildCustomerSearchFilter } from '@/lib/filters/filter-utils';
import { collections } from '@/lib/pocketbase/client';
import type { Customer } from '@/types';
import CheckIcon from '~icons/lucide/check';
import ChevronsUpDownIcon from '~icons/lucide/chevrons-up-down';

export const padIid = (iid: number) => String(iid).padStart(4, '0');

const SEARCH_DEBOUNCE_MS = 300;

interface CustomerPickerSignature {
  Args: {
    selected: Customer | null;
    onSelect: (customer: Customer) => void;
    invalid?: boolean;
    errorId?: string;
  };
}

class CustomerPicker extends Component<CustomerPickerSignature> {
  @tracked open = false;
  @tracked search = '';
  @tracked results: Customer[] = [];
  @tracked isSearching = false;

  private searchTimer?: ReturnType<typeof setTimeout>;
  private requestId = 0;

  willDestroy() {
    super.willDestroy();
    clearTimeout(this.searchTimer);
  }

  private async runSearch(term: string) {
    const requestId = ++this.requestId;
    const isStale = () =>
      requestId !== this.requestId || isDestroying(this) || isDestroyed(this);
    this.isSearching = true;
    try {
      const result = await collections.customers().getList<Customer>(1, 20, {
        filter: buildCustomerSearchFilter(term),
        sort: /^\d+$/.test(term) ? 'iid' : 'lastname,firstname',
      });
      if (!isStale()) this.results = result.items;
    } catch (err) {
      console.error('Error searching customers:', err);
    } finally {
      if (!isStale()) this.isSearching = false;
    }
  }

  private setSearchTerm(term: string) {
    this.search = term;
    clearTimeout(this.searchTimer);
    if (term.length < 2) {
      this.requestId++;
      this.results = [];
      this.isSearching = false;
      return;
    }
    this.searchTimer = setTimeout(
      () => void this.runSearch(term),
      SEARCH_DEBOUNCE_MS,
    );
  }

  get searched() {
    return this.search.length >= 2;
  }

  setOpen = (open: boolean) => {
    this.open = open;
  };

  setSearch = (event: Event) => {
    this.setSearchTerm((event.target as HTMLInputElement).value);
  };

  select = (customer: Customer) => {
    this.open = false;
    this.setSearchTerm('');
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
