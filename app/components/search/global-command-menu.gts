/**
 * Global command menu (O → S) for searching across all entities
 */

import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { guidFor } from '@ember/object/internals';
import { service } from '@ember/service';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { eq, gt } from 'ember-truth-helpers';

import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import {
  autofocus,
  scrollIntoViewWhen,
  trapFocus,
} from '@/lib/keyboard-shortcuts/dom-modifiers';
import { collections, pb } from '@/lib/pocketbase/client';
import { cn } from '@/lib/utils';

import type UiService from '@/services/ui';
import type { Customer, Item, RentalExpanded, Reservation } from '@/types';
import type { ComponentLike } from '@glint/template';
import type RouterService from '@ember/routing/router-service';

import Calendar from '~icons/lucide/calendar';
import FileText from '~icons/lucide/file-text';
import Loader2 from '~icons/lucide/loader-circle';
import Package from '~icons/lucide/package';
import Search from '~icons/lucide/search';
import User from '~icons/lucide/user';
import { currentLocale } from '@/lib/i18n';

type Icon = ComponentLike<{ Element: SVGElement }>;

interface QuickNavEntry {
  label: string;
  path: string;
  icon: Icon;
}

const QUICK_NAV: QuickNavEntry[] = [
  { label: 'Kund:innen', path: '/customers', icon: User },
  { label: 'Gegenstände', path: '/items', icon: Package },
  { label: 'Reservierungen', path: '/reservations', icon: Calendar },
  { label: 'Leihvorgänge', path: '/rentals', icon: FileText },
];

interface ResultRow {
  id: string;
  /** Position in the flat list that the arrow keys move through */
  index: number;
  primaryText: string;
  secondaryText?: string;
  metaText?: string;
}

interface ResultGroup {
  key: string;
  route: string;
  heading: string;
  headingClass: string;
  icon: Icon;
  metaClass: string;
  rows: ResultRow[];
}

const OPTION_CLASS =
  'flex items-center gap-3 px-3 py-2 rounded-md cursor-pointer transition-colors';

const padIid = (iid: number | undefined) => String(iid).padStart(4, '0');

const localeDate = (value: string) =>
  new Date(value).toLocaleDateString(currentLocale());

interface SearchResults {
  customers: Customer[];
  items: Item[];
  reservations: Reservation[];
  rentals: RentalExpanded[];
}

const NO_RESULTS: SearchResults = {
  customers: [],
  items: [],
  reservations: [],
  rentals: [],
};

class CommandMenuBody extends Component<{
  Args: { onClose: () => void };
}> {
  @service declare router: RouterService;

  @tracked query = '';
  @tracked results = NO_RESULTS;
  @tracked isSearching = false;
  @tracked selectedIndex = 0;

  searchTimer?: ReturnType<typeof setTimeout>;
  requestId = 0;

  listboxId = `${guidFor(this)}-listbox`;

  optionId = (index: number) => `${this.listboxId}-option-${index}`;

  groupHeadingId = (key: string) => `${this.listboxId}-${key}`;

  willDestroy() {
    super.willDestroy();
    clearTimeout(this.searchTimer);
  }

  search = async (searchTerm: string, requestId: number) => {
    this.isSearching = true;

    const isNumeric = /^\d+$/.test(searchTerm);
    const numericIID = isNumeric ? parseInt(searchTerm, 10) : null;

    const customerFilter = isNumeric
      ? pb.filter('firstname ~ {:q} || lastname ~ {:q} || iid = {:iid}', {
          q: searchTerm,
          iid: numericIID,
        })
      : pb.filter('firstname ~ {:q} || lastname ~ {:q}', { q: searchTerm });

    const itemFilter = isNumeric
      ? pb.filter(
          '(name ~ {:q} || brand ~ {:q} || iid = {:iid}) && status != "deleted"',
          { q: searchTerm, iid: numericIID },
        )
      : pb.filter('(name ~ {:q} || brand ~ {:q}) && status != "deleted"', {
          q: searchTerm,
        });

    const reservationFilter = isNumeric
      ? pb.filter('customer_name ~ {:q} || customer_iid = {:iid}', {
          q: searchTerm,
          iid: numericIID,
        })
      : pb.filter('customer_name ~ {:q}', { q: searchTerm });

    const rentalFilter = pb.filter(
      'customer.firstname ~ {:q} || customer.lastname ~ {:q}',
      { q: searchTerm },
    );

    const logged = (error: unknown) => {
      console.error('Search error:', error);
      return [];
    };

    const [customers, items, reservations, rentals] = await Promise.all([
      collections
        .customers()
        .getList<Customer>(1, 5, { filter: customerFilter, sort: '-created' })
        .then((res) => res.items)
        .catch(logged),
      collections
        .items()
        .getList<Item>(1, 5, { filter: itemFilter, sort: '-created' })
        .then((res) => res.items)
        .catch(logged),
      collections
        .reservations()
        .getList<Reservation>(1, 5, {
          filter: reservationFilter,
          sort: '-created',
          expand: 'items',
        })
        .then((res) => res.items)
        .catch(logged),
      collections
        .rentals()
        .getList<RentalExpanded>(1, 5, {
          filter: rentalFilter,
          sort: '-created',
          expand: 'customer,items',
        })
        .then((res) => res.items)
        .catch(logged),
    ]);
    if (
      isDestroying(this) ||
      isDestroyed(this) ||
      requestId !== this.requestId
    ) {
      return;
    }

    this.results = { customers, items, reservations, rentals };
    this.selectedIndex = 0;
    this.isSearching = false;
  };

  get groups(): ResultGroup[] {
    if (!this.query) return [];
    const { customers, items, reservations, rentals } = this.results;

    let index = 0;
    const groups: ResultGroup[] = [
      {
        key: 'customers',
        route: 'customers',
        heading: `Kund:innen (${customers.length})`,
        headingClass: '',
        icon: User,
        metaClass: 'text-xs font-mono shrink-0',
        rows: customers.map((customer) => ({
          id: customer.id,
          index: index++,
          primaryText: `${customer.firstname} ${customer.lastname}`,
          secondaryText: customer.email,
          metaText: `#${padIid(customer.iid)}`,
        })),
      },
      {
        key: 'items',
        route: 'items',
        heading: `Gegenstände (${items.length})`,
        headingClass: 'mt-2',
        icon: Package,
        metaClass: 'text-xs font-mono shrink-0',
        rows: items.map((item) => ({
          id: item.id,
          index: index++,
          primaryText: item.name,
          secondaryText: item.brand,
          metaText: `#${padIid(item.iid)}`,
        })),
      },
      {
        key: 'reservations',
        route: 'reservations',
        heading: `Reservierungen (${reservations.length})`,
        headingClass: 'mt-2',
        icon: Calendar,
        metaClass: 'text-xs shrink-0',
        rows: reservations.map((reservation) => ({
          id: reservation.id,
          index: index++,
          primaryText: reservation.customer_name,
          metaText: localeDate(reservation.pickup),
        })),
      },
      {
        key: 'rentals',
        route: 'rentals',
        heading: `Leihvorgänge (${rentals.length})`,
        headingClass: 'mt-2',
        icon: FileText,
        metaClass: 'text-xs shrink-0',
        rows: rentals.map((rental) => {
          const customer = rental.expand?.customer;
          return {
            id: rental.id,
            index: index++,
            primaryText: customer
              ? `${customer.firstname} ${customer.lastname}`
              : 'Unbekannt',
            metaText: localeDate(rental.rented_on),
          };
        }),
      },
    ];
    return groups.filter((group) => group.rows.length > 0);
  }

  /** Paths in arrow-key order: the results, or the quick navigation. */
  get paths(): string[] {
    if (!this.query) return QUICK_NAV.map((entry) => entry.path);
    return this.groups.flatMap((group) =>
      group.rows.map((row) => `/${group.route}?open=${row.id}`),
    );
  }

  get totalResults() {
    return this.query ? this.paths.length : 0;
  }

  get resultCountText() {
    const total = this.totalResults;
    return `${total} Ergebnis${total !== 1 ? 'se' : ''} gefunden`;
  }

  get statusText() {
    if (!this.query || this.isSearching) return '';
    return this.totalResults > 0
      ? this.resultCountText
      : 'Keine Ergebnisse gefunden';
  }

  get activeDescendant() {
    return this.selectedIndex < this.paths.length
      ? this.optionId(this.selectedIndex)
      : undefined;
  }

  handleInput = (event: Event) => {
    const query = (event.target as HTMLInputElement).value;
    this.query = query;

    clearTimeout(this.searchTimer);
    const requestId = ++this.requestId;
    if (query.length < 2) {
      this.results = NO_RESULTS;
      this.selectedIndex = 0;
      this.isSearching = false;
      return;
    }
    this.searchTimer = setTimeout(
      () => void this.search(query, requestId),
      300,
    );
  };

  handleKeyDown = (event: KeyboardEvent) => {
    const count = this.paths.length;

    if (event.key === 'ArrowDown') {
      event.preventDefault();
      if (count) this.selectedIndex = (this.selectedIndex + 1) % count;
    } else if (event.key === 'ArrowUp') {
      event.preventDefault();
      if (count) this.selectedIndex = (this.selectedIndex - 1 + count) % count;
    } else if (event.key === 'Enter') {
      event.preventDefault();
      this.open(this.selectedIndex);
    } else if (event.key === 'Escape') {
      this.args.onClose();
    }
  };

  open = (index: number) => {
    const path = this.paths[index];
    if (!path) return;
    this.args.onClose();
    // `at` makes a repeated open of the same record a new transition
    void this.router.transitionTo(
      path.includes('?') ? `${path}&at=${Date.now()}` : path,
    );
  };

  <template>
    <div class="flex items-center gap-3 border-b px-4 py-3" {{trapFocus}}>
      <Search class="size-5 text-muted-foreground" />
      <Input
        @type="text"
        @class="border-0 shadow-none focus-visible:ring-0 text-base h-auto p-0"
        role="combobox"
        aria-label="Globale Suche"
        aria-autocomplete="list"
        aria-expanded={{if (gt this.paths.length 0) "true" "false"}}
        aria-controls={{if (gt this.paths.length 0) this.listboxId}}
        aria-activedescendant={{this.activeDescendant}}
        placeholder="Suche Kund:innen, Gegenstände, Reservierungen, Leihvorgänge..."
        value={{this.query}}
        {{on "input" this.handleInput}}
        {{on "keydown" this.handleKeyDown}}
        {{autofocus}}
      />
      {{#if this.isSearching}}
        <Loader2 class="size-4 animate-spin text-muted-foreground" />
      {{/if}}
    </div>

    <div role="status" class="sr-only">{{this.statusText}}</div>

    <div class="max-h-[400px] overflow-y-auto">
      {{#if this.query}}
        {{#if (gt this.totalResults 0)}}
          {{! template-lint-disable require-context-role }}
          <div
            class="p-2"
            role="listbox"
            id={{this.listboxId}}
            aria-label="Suchergebnisse"
          >
            {{#each this.groups key="key" as |group|}}
              <div
                role="group"
                aria-labelledby={{this.groupHeadingId group.key}}
              >
                <div
                  id={{this.groupHeadingId group.key}}
                  aria-hidden="true"
                  class={{cn
                    "px-3 py-2 text-xs font-medium text-muted-foreground"
                    group.headingClass
                  }}
                >
                  {{group.heading}}
                </div>
                {{#each group.rows key="id" as |row|}}
                  {{#let (eq this.selectedIndex row.index) as |isSelected|}}
                    {{! template-lint-disable no-invalid-interactive }}
                    <div
                      id={{this.optionId row.index}}
                      role="option"
                      aria-selected={{if isSelected "true" "false"}}
                      class={{cn
                        OPTION_CLASS
                        (if
                          isSelected
                          "bg-primary text-primary-foreground"
                          "hover:bg-muted"
                        )
                      }}
                      {{on "click" (fn this.open row.index)}}
                      {{scrollIntoViewWhen isSelected}}
                    >
                      <group.icon class="size-4 shrink-0" />
                      <div class="flex-1 min-w-0">
                        <div class="font-medium truncate">
                          {{row.primaryText}}
                        </div>
                        {{#if row.secondaryText}}
                          <div
                            class={{cn
                              "text-xs truncate"
                              (if
                                isSelected
                                "text-primary-foreground/80"
                                "text-muted-foreground"
                              )
                            }}
                          >
                            {{row.secondaryText}}
                          </div>
                        {{/if}}
                      </div>
                      <div
                        class={{cn
                          group.metaClass
                          (if
                            isSelected
                            "text-primary-foreground/80"
                            "text-muted-foreground"
                          )
                        }}
                      >
                        {{row.metaText}}
                      </div>
                    </div>
                  {{/let}}
                {{/each}}
              </div>
            {{/each}}
          </div>

          <div
            aria-hidden="true"
            class="border-t px-4 py-2 text-center text-xs text-muted-foreground"
          >
            {{this.resultCountText}}
          </div>
        {{else if this.isSearching}}
          {{! nothing while searching }}
        {{else}}
          <div class="py-12 text-center text-sm text-muted-foreground">
            Keine Ergebnisse gefunden
          </div>
        {{/if}}
      {{else}}
        {{! template-lint-disable require-context-role }}
        <div
          class="p-2"
          role="listbox"
          id={{this.listboxId}}
          aria-label="Schnellnavigation"
        >
          <div
            aria-hidden="true"
            class="px-3 py-2 text-xs font-medium text-muted-foreground"
          >
            Schnellnavigation
          </div>
          {{#each QUICK_NAV key="path" as |entry index|}}
            {{#let (eq this.selectedIndex index) as |isSelected|}}
              {{! template-lint-disable no-invalid-interactive }}
              <div
                id={{this.optionId index}}
                role="option"
                aria-selected={{if isSelected "true" "false"}}
                class={{cn
                  OPTION_CLASS
                  (if
                    isSelected
                    "bg-primary text-primary-foreground"
                    "hover:bg-muted"
                  )
                }}
                {{on "click" (fn this.open index)}}
                {{scrollIntoViewWhen isSelected}}
              >
                <entry.icon class="size-4" />
                <span class="font-medium">{{entry.label}}</span>
              </div>
            {{/let}}
          {{/each}}
        </div>
      {{/if}}
    </div>

    <div
      class="border-t px-4 py-2 flex items-center justify-between text-xs text-muted-foreground"
    >
      <div class="flex items-center gap-4">
        <div class="flex items-center gap-1">
          <kbd class="px-1.5 py-0.5 bg-muted rounded text-xs">↑↓</kbd>
          <span>Navigieren</span>
        </div>
        <div class="flex items-center gap-1">
          <kbd class="px-1.5 py-0.5 bg-muted rounded text-xs">↵</kbd>
          <span>Auswählen</span>
        </div>
        <div class="flex items-center gap-1">
          <kbd class="px-1.5 py-0.5 bg-muted rounded text-xs">Esc</kbd>
          <span>Schließen</span>
        </div>
      </div>
    </div>
  </template>
}

export default class GlobalCommandMenu extends Component {
  @service declare ui: UiService;

  setOpen = (open: boolean) => {
    this.ui.commandMenuOpen = open;
  };

  close = () => this.setOpen(false);

  <template>
    <Dialog @open={{this.ui.commandMenuOpen}} @onOpenChange={{this.setOpen}}>
      <DialogContent @class="max-w-2xl p-0" @showCloseButton={{false}}>
        <DialogHeader @class="sr-only">
          <DialogTitle>Globale Suche</DialogTitle>
          <DialogDescription>
            Suche nach Kund:innen, Gegenständen, Reservierungen und
            Leihvorgängen
          </DialogDescription>
        </DialogHeader>
        <CommandMenuBody @onClose={{this.close}} />
      </DialogContent>
    </Dialog>
  </template>
}
