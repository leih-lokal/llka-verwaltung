/**
 * Item selector for the label designer
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import { type Registry as Services, service } from '@ember/service';
import { t } from 'ember-intl';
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
import { pb } from '@/lib/pocketbase/client';
import { cn } from '@/lib/utils';
import type ToastService from '@/services/toast';
import type { Item } from '@/types';
import Check from '~icons/lucide/check';
import ChevronsUpDown from '~icons/lucide/chevrons-up-down';

const formatItemLabel = (item: Item) =>
  `#${String(item.iid).padStart(4, '0')} - ${item.name}`;

const itemValue = (item: Item) =>
  `${item.iid} ${item.name} ${item.brand || ''} ${item.model || ''}`;

interface ItemSelectorSignature {
  Args: {
    selectedItem: Item | null;
    onItemSelect: (item: Item | null) => void;
  };
}

export class ItemSelector extends Component<ItemSelectorSignature> {
  @service declare intl: Services['intl'];
  @service declare toast: ToastService;

  @tracked open = false;
  @tracked items: Item[] = [];
  @tracked loading = true;

  constructor(owner: Owner, args: ItemSelectorSignature['Args']) {
    super(owner, args);
    void this.fetchItems();
  }

  async fetchItems() {
    try {
      const records = await pb.collection('item').getFullList<Item>({
        sort: 'iid',
        filter: 'status != "deleted"',
      });
      if (isDestroying(this) || isDestroyed(this)) return;
      this.items = records;
    } catch (error) {
      console.error('Error fetching items:', error);
      this.toast.error(this.intl.t('label-designer.selector.load-error'));
    } finally {
      if (!isDestroying(this) && !isDestroyed(this)) this.loading = false;
    }
  }

  setOpen = (open: boolean) => {
    this.open = open;
  };

  select = (item: Item) => {
    this.args.onItemSelect(item);
    this.open = false;
  };

  checkClass = (item: Item) =>
    cn(
      'mr-2 h-4 w-4',
      this.args.selectedItem?.id === item.id ? 'opacity-100' : 'opacity-0',
    );

  closeOnEscape = (event: KeyboardEvent) => {
    if (event.key === 'Escape') this.open = false;
  };

  <template>
    <div class="space-y-2">
      <label class="text-sm font-medium">{{t
          "label-designer.selector.label"
        }}</label>
      <Popover @open={{this.open}} @onOpenChange={{this.setOpen}}>
        <PopoverTrigger @asChild={{true}} as |trigger|>
          <Button
            @variant="outline"
            role="combobox"
            aria-expanded={{if this.open "true" "false"}}
            @class="w-full justify-between"
            {{trigger.modifiers}}
          >
            {{#if @selectedItem}}
              {{formatItemLabel @selectedItem}}
            {{else}}
              <span class="text-muted-foreground">
                {{t "label-designer.selector.placeholder"}}
              </span>
            {{/if}}
            <ChevronsUpDown class="ml-2 h-4 w-4 shrink-0 opacity-50" />
          </Button>
        </PopoverTrigger>
        <PopoverContent
          @class="w-[500px] p-0"
          {{on "keydown" this.closeOnEscape}}
        >
          <Command>
            <CommandInput @placeholder={{t "label-designer.selector.search"}} />
            <CommandList>
              <CommandEmpty>
                {{#if this.loading}}
                  {{t "label-designer.selector.loading"}}
                {{else}}
                  {{t "label-designer.selector.empty"}}
                {{/if}}
              </CommandEmpty>
              <CommandGroup>
                {{#each this.items key="id" as |item|}}
                  <CommandItem
                    @value={{itemValue item}}
                    @onSelect={{fn this.select item}}
                  >
                    <Check class={{this.checkClass item}} />
                    {{formatItemLabel item}}
                  </CommandItem>
                {{/each}}
              </CommandGroup>
            </CommandList>
          </Command>
        </PopoverContent>
      </Popover>
    </div>
  </template>
}
