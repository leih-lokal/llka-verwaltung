/**
 * Enhanced search bar with integrated filter button and inline filter chips
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import type { ActiveFilter } from '@/lib/list/filters';
import { FilterChip } from './filter-chip';
import Search from '~icons/lucide/search';
import SlidersHorizontal from '~icons/lucide/sliders-horizontal';

export interface SearchBarSignature {
  Args: {
    /** Current search query */
    value: string;
    onChange: (value: string) => void;
    /** Default "Suchen..." */
    placeholder?: string;
    disabled?: boolean;
    /** Active filters, shown as chips */
    filters?: ActiveFilter[];
    onRemoveFilter?: (filterId: string) => void;
    onFilterClick?: () => void;
    /** Number of active filters (shown on button) */
    filterCount?: number;
  };
}

const noop = () => {};

export class SearchBar extends Component<SearchBarSignature> {
  @tracked isFocused = false;

  get placeholder() {
    return this.args.placeholder ?? 'Suchen...';
  }

  // A placeholder is no label: it disappears on input and isn't reliably announced
  get ariaLabel() {
    return this.placeholder.replace(/[.…]+$/, '');
  }

  get showFilterChips() {
    return (this.args.filters?.length ?? 0) > 0;
  }

  get containerClass() {
    return `
          relative flex items-center gap-2
          border-2 rounded-md transition-all h-10
          ${
            this.isFocused
              ? 'border-primary ring-2 ring-primary/20'
              : 'border-input hover:border-primary/50'
          }
          ${this.args.disabled ? 'opacity-50 cursor-not-allowed' : ''}
        `;
  }

  get inputClass() {
    return `
            flex-1 border-0 focus-visible:ring-0 focus-visible:ring-offset-0
            bg-transparent py-2
            ${this.showFilterChips ? 'pl-2' : 'pl-9'}
            pr-[75px]
          `;
  }

  handleInput = (event: Event) => {
    this.args.onChange((event.target as HTMLInputElement).value);
  };

  setFocused = (focused: boolean) => {
    this.isFocused = focused;
  };

  removeFilter = (filterId: string) => {
    this.args.onRemoveFilter?.(filterId);
  };

  <template>
    <div class="relative w-full">
      <div class={{this.containerClass}}>
        <div class="absolute left-3 top-3 pointer-events-none">
          <Search class="h-4 w-4 text-muted-foreground" />
        </div>

        {{#if this.showFilterChips}}
          <div class="flex flex-wrap gap-1.5 pl-9 pr-2 py-2">
            {{#each @filters key="id" as |filter|}}
              <FilterChip
                @label={{filter.label}}
                @type={{filter.type}}
                @onRemove={{fn this.removeFilter filter.id}}
              />
            {{/each}}
          </div>
        {{/if}}

        <Input
          @type="text"
          @class={{this.inputClass}}
          value={{@value}}
          placeholder={{this.placeholder}}
          aria-label={{this.ariaLabel}}
          disabled={{@disabled}}
          {{on "input" this.handleInput}}
          {{on "focus" (fn this.setFocused true)}}
          {{on "blur" (fn this.setFocused false)}}
        />

        <Button
          @variant={{if @filterCount "default" "ghost"}}
          @size="sm"
          @disabled={{@disabled}}
          @class="absolute right-1 h-7 px-2 gap-1.5"
          {{on "click" (if @onFilterClick @onFilterClick noop)}}
        >
          <SlidersHorizontal class="h-4 w-4" />
          <span class="text-xs font-medium">Filter</span>
          {{#if @filterCount}}
            <span class="ml-0.5 text-xs font-medium">({{@filterCount}})</span>
          {{/if}}
        </Button>
      </div>
    </div>
  </template>
}
