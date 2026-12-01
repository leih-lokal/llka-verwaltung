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
import { FormattedId } from '@/components/ui/formatted-id';
import {
  Popover,
  PopoverContent,
  PopoverTrigger,
} from '@/components/ui/popover';
import { cn } from '@/lib/utils';
import { formatCurrency } from '@/lib/utils/formatting';
import type DbService from '@/services/db';
import { ItemStatus, type Item } from '@/types';
import CheckIcon from '~icons/lucide/check';
import ChevronsUpDownIcon from '~icons/lucide/chevrons-up-down';

const contains = (value: string | undefined, term: string) =>
  (value ?? '').toLowerCase().includes(term.toLowerCase());

/** Rentable items (instock or reserved) matching iid, name, brand or model. */
export function searchItems(items: Item[], term: string) {
  const iid = /^\d+$/.test(term) ? parseInt(term, 10) : null;
  return items
    .filter(
      (item) =>
        (item.status === ItemStatus.InStock ||
          item.status === ItemStatus.Reserved) &&
        (item.iid === iid ||
          contains(item.name, term) ||
          contains(item.brand, term) ||
          contains(item.model, term)),
    )
    .sort((a, b) => a.name.localeCompare(b.name));
}

interface ItemPickerSignature {
  Args: {
    selected: Item[];
    onSelect: (item: Item) => void;
    invalid?: boolean;
    errorId?: string;
  };
}

class ItemPicker extends Component<ItemPickerSignature> {
  @service declare db: DbService;

  @tracked open = false;
  @tracked search = '';
  isSearching = false;

  get results() {
    if (this.search.length < 2) return [];
    return searchItems(this.db.items, this.search).slice(0, 20);
  }

  get searched() {
    return this.search.length >= 2;
  }

  get manySelected() {
    return this.args.selected.length > 1;
  }

  setOpen = (open: boolean) => {
    this.open = open;
  };

  setSearch = (event: Event) => {
    this.search = (event.target as HTMLInputElement).value;
  };

  select = (item: Item) => {
    // an item that is already selected leaves the popover open, as in React
    if (!this.isSelected(item)) {
      this.open = false;
      this.search = '';
    }
    this.args.onSelect(item);
  };

  closeOnEscape = (event: KeyboardEvent) => {
    if (event.key !== 'Escape') return;
    event.stopPropagation();
    this.open = false;
  };

  isSelected = (item: Item) =>
    this.args.selected.some((each) => each.id === item.id);

  thumbnail = (item: Item) =>
    item.images?.[0] ? this.db.itemImageUrl(item, item.images[0]) : null;

  <template>
    <Popover @open={{this.open}} @onOpenChange={{this.setOpen}}>
      <PopoverTrigger @asChild={{true}} as |trigger|>
        <Button
          id="item"
          @variant="outline"
          role="combobox"
          aria-expanded={{if this.open "true" "false"}}
          aria-invalid={{if @invalid "true"}}
          aria-describedby={{if @invalid @errorId}}
          @class="w-full justify-between mt-1"
          {{trigger.modifiers}}
        >
          {{#if @selected.length}}
            {{@selected.length}}
            Gegenstand{{if this.manySelected "e"}}
            ausgewählt
          {{else}}
            Gegenstand hinzufügen...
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
            @placeholder="Gegenstand suchen (Name, Nr, Marke)..."
            {{on "input" this.setSearch}}
          />
          <CommandList>
            {{#if this.isSearching}}
              <div class="py-6 text-center text-sm">Suche...</div>
            {{else if this.results.length}}
              <CommandGroup>
                {{#each this.results key="id" as |item|}}
                  {{! keywords hold the search term: the command must not filter }}
                  <CommandItem
                    @value={{item.id}}
                    @keywords={{array this.search}}
                    @onSelect={{fn this.select item}}
                    @class="group"
                  >
                    <CheckIcon
                      class={{cn
                        "mr-2 h-4 w-4 group-aria-selected:text-white"
                        (if (this.isSelected item) "opacity-100" "opacity-0")
                      }}
                    />
                    <div
                      class="mr-2 w-10 h-10 shrink-0 overflow-hidden border border-border bg-muted"
                    >
                      {{#let (this.thumbnail item) as |src|}}
                        {{#if src}}
                          <img
                            src={{src}}
                            alt=""
                            class="w-full h-full object-cover"
                            loading="lazy"
                            decoding="async"
                            width="40"
                            height="40"
                          />
                        {{/if}}
                      {{/let}}
                    </div>
                    <span class="mr-2">
                      <FormattedId @id={{item.iid}} @size="md" />
                    </span>
                    <span
                      class="flex-1 group-aria-selected:text-white"
                    >{{item.name}}</span>
                    <span
                      class="text-muted-foreground text-xs ml-2 group-aria-selected:text-white"
                    >
                      {{formatCurrency item.deposit}}
                    </span>
                  </CommandItem>
                {{/each}}
              </CommandGroup>
            {{else if this.searched}}
              <CommandEmpty>Kein Gegenstand gefunden.</CommandEmpty>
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

export { ItemPicker };
