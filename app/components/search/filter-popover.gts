/**
 * Filter popover with tabs for different filter types
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import type { TOC } from '@ember/component/template-only';
import { concat, fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { eq } from 'ember-truth-helpers';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import {
  Popover,
  PopoverContent,
  PopoverTrigger,
} from '@/components/ui/popover';
import { Separator } from '@/components/ui/separator';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import { getHighlightColorClasses } from '@/lib/constants/colors';
import type { FilterConfig } from '@/lib/filters/filter-configs';
import {
  DATE_PRESET_LABELS,
  type ActiveFilter,
  type DatePreset,
} from '@/lib/list/filters';
import { cn } from '@/lib/utils';
import Calendar from '~icons/lucide/calendar';
import Check from '~icons/lucide/check';
import Minus from '~icons/lucide/minus';
import { currentLocale } from '@/lib/i18n';

type TriState = 'unchecked' | 'checked' | 'excluded';

interface TriStateCheckboxSignature {
  Element: HTMLButtonElement;
  Args: {
    state: TriState;
    /** Called on click; the caller computes the next state */
    onStateChange: () => void;
    disabled?: boolean;
    class?: string;
  };
}

function ariaChecked(state: TriState) {
  return state === 'checked'
    ? 'true'
    : state === 'excluded'
      ? 'mixed'
      : 'false';
}

function triStateClass(state: TriState, className?: string) {
  return cn(
    'peer border-input size-4 shrink-0 rounded-[4px] border shadow-xs',
    'transition-all outline-none focus-visible:ring-[3px] focus-visible:ring-ring/50',
    'disabled:cursor-not-allowed disabled:opacity-50',
    state === 'checked' && 'bg-primary text-primary-foreground border-primary',
    state === 'excluded' &&
      'bg-destructive text-destructive-foreground border-destructive',
    state === 'unchecked' && 'bg-background',
    className,
  );
}

/**
 * Tri-state checkbox (port of components/ui/tri-state-checkbox.tsx)
 * Cycles through: unchecked → checked (tick) → excluded (minus) → unchecked
 */
export const TriStateCheckbox: TOC<TriStateCheckboxSignature> = <template>
  {{! template-lint-disable require-presentational-children }}
  <button
    type="button"
    role="checkbox"
    aria-checked={{ariaChecked @state}}
    disabled={{@disabled}}
    data-state={{@state}}
    class={{triStateClass @state @class}}
    {{on "click" @onStateChange}}
    ...attributes
  >
    <span class="grid place-content-center text-current transition-none">
      {{#if (eq @state "checked")}}
        <Check class="size-3.5" />
      {{else if (eq @state "excluded")}}
        <Minus class="size-3.5" />
      {{/if}}
    </span>
  </button>
</template>;

const TabCount: TOC<{ Args: { count: number } }> = <template>
  {{#if @count}}
    <span
      class="absolute -top-1 -right-1 h-4 w-4 rounded-full bg-primary text-[10px] text-primary-foreground flex items-center justify-center"
    >
      {{@count}}
    </span>
  {{/if}}
</template>;

function optionLabelClass(state: TriState, extra?: string) {
  return cn(
    'text-sm leading-none peer-disabled:cursor-not-allowed peer-disabled:opacity-70 cursor-pointer',
    extra,
    state === 'excluded' && 'line-through text-muted-foreground',
  );
}

function colorDotClass(value: string) {
  return cn(
    'size-3 rounded-full shrink-0',
    getHighlightColorClasses(value)?.solid,
  );
}

function isColorOption(config: FilterConfig, value: string) {
  return config.id === 'highlight_color' && !!getHighlightColorClasses(value);
}

function minPlaceholder(config: FilterConfig) {
  return `Min (${config.min || 0})`;
}

function maxPlaceholder(config: FilterConfig) {
  return `Max (${config.max || '∞'})`;
}

const DATE_PRESETS = (
  Object.entries(DATE_PRESET_LABELS) as [DatePreset, string][]
).map(([preset, label]) => ({ preset, label }));

export interface FilterPopoverSignature {
  Args: {
    /** Is popover open */
    open?: boolean;
    onOpenChange?: (open: boolean) => void;
    statusFilters?: FilterConfig[];
    dateFilters?: FilterConfig[];
    categoryFilters?: FilterConfig[];
    numericFilters?: FilterConfig[];
    textFilters?: FilterConfig[];
    /** Current active filters */
    activeFilters: ActiveFilter[];
    onAddFilter: (filter: Omit<ActiveFilter, 'id'>) => void;
    onRemoveFilter: (filterId: string) => void;
    onClearAll: () => void;
  };
  Blocks: {
    /** The element the popover is placed under (usually the search bar) */
    default: [];
  };
}

export class FilterPopover extends Component<FilterPopoverSignature> {
  @tracked dateRanges: Record<string, { start?: string; end?: string }> = {};
  @tracked numericRanges: Record<string, { min?: string; max?: string }> = {};
  @tracked textValues: Record<string, string> = {};

  // Counted per tab by the fields it offers (a tab can mix filter types,
  // e.g. boolean filters under "Status" or "Kategorie")
  countActive(configs: FilterConfig[] = []) {
    return this.args.activeFilters.filter((f) =>
      configs.some((c) => c.field === f.field),
    ).length;
  }

  get statusCount() {
    return this.countActive(this.args.statusFilters);
  }
  get dateCount() {
    return this.countActive(this.args.dateFilters);
  }
  get categoryCount() {
    return this.countActive(this.args.categoryFilters);
  }
  get numericCount() {
    return this.countActive(this.args.numericFilters);
  }
  get textCount() {
    return this.countActive(this.args.textFilters);
  }

  get defaultTab() {
    const { statusFilters, dateFilters, categoryFilters, numericFilters } =
      this.args;
    return statusFilters?.length
      ? 'status'
      : dateFilters?.length
        ? 'date'
        : categoryFilters?.length
          ? 'category'
          : numericFilters?.length
            ? 'numeric'
            : 'text';
  }

  findFilter(field: string, value: string) {
    return this.args.activeFilters.find(
      (f) => f.field === field && String(f.value) === value,
    );
  }

  stateOf = (field: string, value: string): TriState => {
    const filter = this.findFilter(field, value);
    if (!filter) return 'unchecked';
    return filter.exclude ? 'excluded' : 'checked';
  };

  dateRange = (id: string) => this.dateRanges[id] ?? {};
  numericRange = (id: string) => this.numericRanges[id] ?? {};
  textValue = (id: string) => this.textValues[id] ?? '';

  dateRangeIncomplete = (id: string) =>
    !this.dateRanges[id]?.start || !this.dateRanges[id]?.end;
  numericRangeEmpty = (id: string) =>
    !this.numericRanges[id]?.min && !this.numericRanges[id]?.max;
  textEmpty = (id: string) => !this.textValues[id]?.trim();

  // unchecked → checked → excluded → unchecked
  toggleFilter = (config: FilterConfig, value: string, label: string) => {
    const current = this.stateOf(config.field, value);
    const next: TriState =
      current === 'unchecked'
        ? 'checked'
        : current === 'checked'
          ? 'excluded'
          : 'unchecked';

    const existing = this.findFilter(config.field, value);
    if (existing) this.args.onRemoveFilter(existing.id);

    if (next !== 'unchecked') {
      this.args.onAddFilter({
        type: config.type,
        field: config.field,
        operator: next === 'excluded' ? '!=' : '=',
        value,
        label: `${config.label}: ${next === 'excluded' ? 'NICHT ' : ''}${label}`,
        exclude: next === 'excluded',
      });
    }
  };

  setDateRange = (id: string, key: 'start' | 'end', event: Event) => {
    this.dateRanges = {
      ...this.dateRanges,
      [id]: {
        ...this.dateRanges[id],
        [key]: (event.target as HTMLInputElement).value,
      },
    };
  };

  setNumericRange = (id: string, key: 'min' | 'max', event: Event) => {
    this.numericRanges = {
      ...this.numericRanges,
      [id]: {
        ...this.numericRanges[id],
        [key]: (event.target as HTMLInputElement).value,
      },
    };
  };

  setTextValue = (id: string, event: Event) => {
    this.textValues = {
      ...this.textValues,
      [id]: (event.target as HTMLInputElement).value,
    };
  };

  applyDateRange = (config: FilterConfig) => {
    const range = this.dateRanges[config.id];
    if (range?.start && range?.end) {
      this.args.onAddFilter({
        type: 'date',
        field: config.field,
        operator: '>=',
        value: [range.start, range.end],
        label: `${config.label}: ${new Date(range.start).toLocaleDateString(currentLocale())} - ${new Date(range.end).toLocaleDateString(currentLocale())}`,
      });
      this.dateRanges = {
        ...this.dateRanges,
        [config.id]: { start: '', end: '' },
      };
    }
  };

  // The preset itself is stored (not today's dates), so a persisted "Heute"
  // chip still means today tomorrow.
  quickDateFilter = (config: FilterConfig, preset: DatePreset) => {
    this.args.onAddFilter({
      type: 'date',
      field: config.field,
      operator: '>=',
      value: preset,
      label: `${config.label}: ${DATE_PRESET_LABELS[preset]}`,
    });
  };

  applyNumericRange = (config: FilterConfig) => {
    const range = this.numericRanges[config.id];
    if (range?.min || range?.max) {
      const min = range.min ? Number(range.min) : config.min || 0;
      const max = range.max ? Number(range.max) : config.max || 999999;

      this.args.onAddFilter({
        type: 'numeric',
        field: config.field,
        operator: '>=',
        value: [min, max],
        label: `${config.label}: ${min} - ${max}`,
      });
      this.numericRanges = {
        ...this.numericRanges,
        [config.id]: { min: '', max: '' },
      };
    }
  };

  applyTextFilter = (config: FilterConfig) => {
    const value = this.textValues[config.id]?.trim();
    if (value) {
      this.args.onAddFilter({
        type: 'text',
        field: config.field,
        operator: '~',
        value,
        label: `${config.label}: ${value}`,
      });
      this.textValues = { ...this.textValues, [config.id]: '' };
    }
  };

  <template>
    <div class="relative flex-1">
      {{yield}}
      <Popover @open={{@open}} @onOpenChange={{@onOpenChange}}>
        <PopoverTrigger @asChild={{true}} as |trigger|>
          <div
            class="absolute top-10 left-0 w-0 h-0 pointer-events-none"
            {{trigger.modifiers}}
          ></div>
        </PopoverTrigger>
        <PopoverContent @class="w-80" @align="start" @sideOffset={{5}}>
          <div class="space-y-4">
            <div class="flex items-center justify-between">
              <h4 class="font-semibold text-sm">Filter</h4>
              {{#if @activeFilters.length}}
                <Button @variant="ghost" @size="sm" {{on "click" @onClearAll}}>
                  Alle löschen
                </Button>
              {{/if}}
            </div>

            <Separator />

            <Tabs @defaultValue={{this.defaultTab}} @class="w-full">
              <TabsList @class="grid w-full grid-cols-5">
                {{#if @statusFilters.length}}
                  <TabsTrigger @value="status" @class="text-xs relative">
                    Status
                    <TabCount @count={{this.statusCount}} />
                  </TabsTrigger>
                {{/if}}
                {{#if @dateFilters.length}}
                  <TabsTrigger @value="date" @class="text-xs relative">
                    Datum
                    <TabCount @count={{this.dateCount}} />
                  </TabsTrigger>
                {{/if}}
                {{#if @categoryFilters.length}}
                  <TabsTrigger @value="category" @class="text-xs relative">
                    Kategorie
                    <TabCount @count={{this.categoryCount}} />
                  </TabsTrigger>
                {{/if}}
                {{#if @numericFilters.length}}
                  <TabsTrigger @value="numeric" @class="text-xs relative">
                    Wert
                    <TabCount @count={{this.numericCount}} />
                  </TabsTrigger>
                {{/if}}
                {{#if @textFilters.length}}
                  <TabsTrigger @value="text" @class="text-xs relative">
                    Text
                    <TabCount @count={{this.textCount}} />
                  </TabsTrigger>
                {{/if}}
              </TabsList>

              {{#if @statusFilters.length}}
                <TabsContent
                  @value="status"
                  @class="space-y-3 max-h-64 overflow-y-auto"
                >
                  {{#each @statusFilters key="id" as |config|}}
                    <div class="space-y-2">
                      <Label
                        @class="text-xs font-medium"
                      >{{config.label}}</Label>
                      <div class="space-y-2">
                        {{#each config.options key="value" as |opt|}}
                          {{#let
                            (this.stateOf config.field opt.value)
                            (concat config.id "-" opt.value)
                            as |state inputId|
                          }}
                            <div class="flex items-center space-x-2">
                              <TriStateCheckbox
                                id={{inputId}}
                                @state={{state}}
                                @onStateChange={{fn
                                  this.toggleFilter
                                  config
                                  opt.value
                                  opt.label
                                }}
                              />
                              <label
                                for={{inputId}}
                                class={{optionLabelClass state}}
                              >
                                {{opt.label}}
                                {{#if (eq state "excluded")}}
                                  <span
                                    class="ml-1.5 text-xs text-destructive font-normal"
                                  >(ausgeschlossen)</span>
                                {{/if}}
                              </label>
                            </div>
                          {{/let}}
                        {{/each}}
                      </div>
                    </div>
                  {{/each}}
                </TabsContent>
              {{/if}}

              {{#if @dateFilters.length}}
                <TabsContent
                  @value="date"
                  @class="space-y-4 max-h-64 overflow-y-auto"
                >
                  {{#each @dateFilters key="id" as |config|}}
                    {{#let (this.dateRange config.id) as |range|}}
                      <div class="space-y-2">
                        <Label
                          @class="text-xs font-medium"
                        >{{config.label}}</Label>

                        <div class="grid grid-cols-2 gap-2">
                          {{#each DATE_PRESETS key="preset" as |entry|}}
                            <Button
                              @size="sm"
                              @variant="outline"
                              @class="text-xs"
                              {{on
                                "click"
                                (fn this.quickDateFilter config entry.preset)
                              }}
                            >
                              {{entry.label}}
                            </Button>
                          {{/each}}
                        </div>

                        <Separator @class="my-2" />

                        <Label @class="text-xs text-muted-foreground">Eigener
                          Zeitraum</Label>
                        <div class="grid grid-cols-2 gap-2">
                          <Input
                            @type="date"
                            @class="text-xs"
                            placeholder="Von"
                            value={{range.start}}
                            {{on
                              "input"
                              (fn this.setDateRange config.id "start")
                            }}
                          />
                          <Input
                            @type="date"
                            @class="text-xs"
                            placeholder="Bis"
                            value={{range.end}}
                            {{on
                              "input"
                              (fn this.setDateRange config.id "end")
                            }}
                          />
                        </div>
                        <Button
                          @size="sm"
                          @variant="outline"
                          @class="w-full text-xs"
                          @disabled={{this.dateRangeIncomplete config.id}}
                          {{on "click" (fn this.applyDateRange config)}}
                        >
                          <Calendar class="h-3 w-3 mr-1" />
                          Anwenden
                        </Button>
                      </div>
                    {{/let}}
                  {{/each}}
                </TabsContent>
              {{/if}}

              {{#if @categoryFilters.length}}
                <TabsContent
                  @value="category"
                  @class="space-y-3 max-h-64 overflow-y-auto"
                >
                  {{#each @categoryFilters key="id" as |config|}}
                    <div class="space-y-2">
                      <Label
                        @class="text-xs font-medium"
                      >{{config.label}}</Label>
                      <div class="space-y-2">
                        {{#each config.options key="value" as |opt|}}
                          {{#let
                            (this.stateOf config.field opt.value)
                            (concat config.id "-" opt.value)
                            as |state inputId|
                          }}
                            <div class="flex items-center space-x-2">
                              <TriStateCheckbox
                                id={{inputId}}
                                @state={{state}}
                                @onStateChange={{fn
                                  this.toggleFilter
                                  config
                                  opt.value
                                  opt.label
                                }}
                              />
                              <label
                                for={{inputId}}
                                class={{optionLabelClass
                                  state
                                  "flex items-center gap-2"
                                }}
                              >
                                {{#if (isColorOption config opt.value)}}
                                  <span
                                    class={{colorDotClass opt.value}}
                                  ></span>
                                {{/if}}
                                <span>
                                  {{opt.label}}
                                  {{#if (eq state "excluded")}}
                                    <span
                                      class="ml-1.5 text-xs text-destructive font-normal"
                                    >(ausgeschlossen)</span>
                                  {{/if}}
                                </span>
                              </label>
                            </div>
                          {{/let}}
                        {{/each}}
                      </div>
                    </div>
                  {{/each}}
                </TabsContent>
              {{/if}}

              {{#if @numericFilters.length}}
                <TabsContent
                  @value="numeric"
                  @class="space-y-4 max-h-64 overflow-y-auto"
                >
                  {{#each @numericFilters key="id" as |config|}}
                    {{#let (this.numericRange config.id) as |range|}}
                      <div class="space-y-2">
                        <Label
                          @class="text-xs font-medium"
                        >{{config.label}}</Label>
                        <div class="grid grid-cols-2 gap-2">
                          <Input
                            @type="number"
                            @class="text-xs"
                            placeholder={{minPlaceholder config}}
                            value={{range.min}}
                            min={{config.min}}
                            max={{config.max}}
                            {{on
                              "input"
                              (fn this.setNumericRange config.id "min")
                            }}
                          />
                          <Input
                            @type="number"
                            @class="text-xs"
                            placeholder={{maxPlaceholder config}}
                            value={{range.max}}
                            min={{config.min}}
                            max={{config.max}}
                            {{on
                              "input"
                              (fn this.setNumericRange config.id "max")
                            }}
                          />
                        </div>
                        <Button
                          @size="sm"
                          @variant="outline"
                          @class="w-full text-xs"
                          @disabled={{this.numericRangeEmpty config.id}}
                          {{on "click" (fn this.applyNumericRange config)}}
                        >
                          Anwenden
                        </Button>
                      </div>
                    {{/let}}
                  {{/each}}
                </TabsContent>
              {{/if}}

              {{#if @textFilters.length}}
                <TabsContent
                  @value="text"
                  @class="space-y-4 max-h-64 overflow-y-auto"
                >
                  {{#each @textFilters key="id" as |config|}}
                    <div class="space-y-2">
                      <Label
                        @class="text-xs font-medium"
                      >{{config.label}}</Label>
                      <Input
                        @type="text"
                        @class="text-xs"
                        placeholder={{config.placeholder}}
                        value={{this.textValue config.id}}
                        {{on "input" (fn this.setTextValue config.id)}}
                      />
                      <Button
                        @size="sm"
                        @variant="outline"
                        @class="w-full text-xs"
                        @disabled={{this.textEmpty config.id}}
                        {{on "click" (fn this.applyTextFilter config)}}
                      >
                        Anwenden
                      </Button>
                    </div>
                  {{/each}}
                </TabsContent>
              {{/if}}
            </Tabs>
          </div>
        </PopoverContent>
      </Popover>
    </div>
  </template>
}
