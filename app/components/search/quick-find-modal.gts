/**
 * Global quick find modal for 4-digit ID search (O → F)
 */

import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { service } from '@ember/service';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { and, eq, gt, lt, not } from 'ember-truth-helpers';

import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog';
import {
  autofocus,
  onDocumentKeydown,
  scrollIntoViewWhen,
  trapFocus,
} from '@/lib/keyboard-shortcuts/dom-modifiers';
import { collections, pb } from '@/lib/pocketbase/client';
import { cn } from '@/lib/utils';
import { formatDate } from '@/lib/utils/formatting';

import type UiService from '@/services/ui';
import type {
  Customer,
  Item,
  RentalExpanded,
  ReservationExpanded,
} from '@/types';
import type { ComponentLike } from '@glint/template';
import type RouterService from '@ember/routing/router-service';

import CalendarIcon from '~icons/lucide/calendar';
import Loader2 from '~icons/lucide/loader-circle';
import PackageIcon from '~icons/lucide/package';
import RepeatIcon from '~icons/lucide/repeat';
import UserIcon from '~icons/lucide/user';

const SLOTS = [0, 1, 2, 3];

interface ResultRow {
  id: string;
  /** Position in the flat list; also the digit that opens the row */
  index: number;
  primaryText: string;
  secondaryText: string;
}

interface ResultGroup {
  route: string;
  heading: string;
  icon: ComponentLike<{ Element: SVGElement }>;
  rows: ResultRow[];
}

function formatItemCount(count: number): string {
  return `${count} ${count === 1 ? 'Gegenstand' : 'Gegenstände'}`;
}

interface SearchResults {
  customers: Customer[];
  items: Item[];
  rentals: RentalExpanded[];
  reservations: ReservationExpanded[];
}

const NO_RESULTS: SearchResults = {
  customers: [],
  items: [],
  rentals: [],
  reservations: [],
};

function charAt(value: string, index: number) {
  return value[index] ?? '';
}

class QuickFindBody extends Component<{ Args: { onClose: () => void } }> {
  @service declare router: RouterService;

  @tracked value = '';
  @tracked results = NO_RESULTS;
  @tracked isSearching = false;
  @tracked selectedIndex = 0;
  @tracked isFocused = false;

  requestId = 0;

  search = async (iid: number, requestId: number) => {
    this.isSearching = true;

    const logged = (error: unknown) => {
      console.error('Quick find error:', error);
      return [];
    };

    const [customers, items, rentals, reservations] = await Promise.all([
      collections
        .customers()
        .getList<Customer>(1, 10, {
          filter: pb.filter('iid = {:iid}', { iid }),
        })
        .then((res) => res.items)
        .catch(logged),
      collections
        .items()
        .getList<Item>(1, 10, {
          filter: pb.filter('iid = {:iid} && status != "deleted"', { iid }),
        })
        .then((res) => res.items)
        .catch(logged),
      collections
        .rentals()
        .getList<RentalExpanded>(1, 20, {
          expand: 'customer,items',
          filter: pb.filter('customer.iid = {:iid} || items.iid ?= {:iid}', {
            iid,
          }),
          sort: '-created',
        })
        .then((res) => res.items)
        .catch(logged),
      collections
        .reservations()
        .getList<ReservationExpanded>(1, 20, {
          expand: 'items',
          filter: pb.filter('customer_iid = {:iid} || items.iid ?= {:iid}', {
            iid,
          }),
          sort: '-created',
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

    this.results = { customers, items, rentals, reservations };
    this.selectedIndex = 0;
    this.isSearching = false;
  };

  get groups(): ResultGroup[] {
    const { customers, items, rentals, reservations } = this.results;

    let index = 0;
    const groups: ResultGroup[] = [
      {
        route: 'customers',
        heading: `KUND:INNEN (${customers.length})`,
        icon: UserIcon,
        rows: customers.map((customer) => ({
          id: customer.id,
          index: index++,
          primaryText: `${customer.firstname} ${customer.lastname}`,
          secondaryText: `ID: ${customer.iid}`,
        })),
      },
      {
        route: 'items',
        heading: `GEGENSTÄNDE (${items.length})`,
        icon: PackageIcon,
        rows: items.map((item) => ({
          id: item.id,
          index: index++,
          primaryText: item.name,
          secondaryText: `ID: ${item.iid}`,
        })),
      },
      {
        route: 'rentals',
        heading: `LEIHVORGÄNGE (${rentals.length})`,
        icon: RepeatIcon,
        rows: rentals.map((rental) => ({
          id: rental.id,
          index: index++,
          primaryText: `${rental.expand?.customer?.firstname ?? ''} ${rental.expand?.customer?.lastname ?? ''}`,
          secondaryText: `${formatItemCount(rental.expand?.items?.length || 0)} • ${formatDate(rental.rented_on)}`,
        })),
      },
      {
        route: 'reservations',
        heading: `RESERVIERUNGEN (${reservations.length})`,
        icon: CalendarIcon,
        rows: reservations.map((reservation) => ({
          id: reservation.id,
          index: index++,
          primaryText: reservation.customer_name,
          secondaryText: `${formatItemCount(reservation.expand?.items?.length || 0)} • ${formatDate(reservation.pickup)}`,
        })),
      },
    ];
    return groups.filter((group) => group.rows.length > 0);
  }

  /** Paths in arrow-key order. */
  get paths(): string[] {
    return this.groups.flatMap((group) =>
      group.rows.map((row) => `/${group.route}?open=${row.id}`),
    );
  }

  get totalResults() {
    return this.paths.length;
  }

  get isComplete() {
    return this.value.length === 4;
  }

  /** The slot the next character goes into; the last one when full. */
  get activeSlot() {
    return this.isFocused ? Math.min(this.value.length, 3) : -1;
  }

  handleInput = (event: Event) => {
    const value = (event.target as HTMLInputElement).value;
    this.value = value;

    const requestId = ++this.requestId;
    if (value.length !== 4) {
      this.results = NO_RESULTS;
      this.isSearching = false;
      return;
    }

    const iid = parseInt(value, 10);
    if (isNaN(iid)) return;
    void this.search(iid, requestId);
  };

  setFocused = (focused: boolean) => {
    this.isFocused = focused;
  };

  handleKeyDown = (event: KeyboardEvent) => {
    const count = this.paths.length;
    if (count === 0) return;

    if (event.key === 'ArrowDown') {
      event.preventDefault();
      this.selectedIndex = Math.min(this.selectedIndex + 1, count - 1);
    } else if (event.key === 'ArrowUp') {
      event.preventDefault();
      this.selectedIndex = Math.max(this.selectedIndex - 1, 0);
    } else if (event.key === 'Enter') {
      event.preventDefault();
      this.open(this.selectedIndex);
    } else if (event.key >= '0' && event.key <= '9') {
      const numIndex = parseInt(event.key, 10);
      if (numIndex < count) {
        event.preventDefault();
        this.open(numIndex);
      }
    }
  };

  open = (index: number) => {
    const path = this.paths[index];
    if (!path) return;
    this.args.onClose();
    // `at` makes a repeated open of the same record a new transition
    void this.router.transitionTo(`${path}&at=${Date.now()}`);
  };

  <template>
    <div
      class="flex flex-col gap-6 py-4"
      {{onDocumentKeydown this.handleKeyDown}}
      {{trapFocus}}
    >
      <div class="flex justify-center">
        {{! ui/input-otp does not exist in shadcn-ember: slots under one transparent input, as input-otp renders them }}
        <div
          class="relative flex items-center gap-2 has-[:disabled]:opacity-50"
        >
          <div class="flex items-center gap-3">
            {{#each SLOTS as |slot|}}
              {{#let
                (eq this.activeSlot slot) (charAt this.value slot)
                as |isActive char|
              }}
                <div
                  class={{cn
                    "border-input relative flex h-10 w-10 items-center justify-center border-y border-r text-sm transition-all first:rounded-l-md first:border-l last:rounded-r-md"
                    (if isActive "ring-ring/50 z-10 ring-[3px]")
                    "h-16 w-16 text-2xl font-bold"
                  }}
                >
                  {{char}}
                  {{#if (and isActive (not char))}}
                    <div
                      class="pointer-events-none absolute inset-0 flex items-center justify-center"
                    >
                      <div
                        class="animate-caret-blink bg-foreground h-4 w-px duration-1000"
                      ></div>
                    </div>
                  {{/if}}
                </div>
              {{/let}}
            {{/each}}
          </div>
          <input
            class="absolute inset-0 h-full w-full opacity-0 disabled:cursor-not-allowed"
            aria-label="ID"
            maxlength="4"
            inputmode="numeric"
            autocomplete="one-time-code"
            value={{this.value}}
            {{on "input" this.handleInput}}
            {{on "focus" (fn this.setFocused true)}}
            {{on "blur" (fn this.setFocused false)}}
            {{autofocus}}
          />
        </div>
      </div>

      {{#if this.isSearching}}
        <div
          class="flex items-center justify-center gap-2 text-muted-foreground text-sm"
        >
          <Loader2 class="h-4 w-4 animate-spin" />
          <span>Suche…</span>
        </div>
      {{else if (gt this.totalResults 0)}}
        <div class="flex flex-col gap-3 max-h-[400px] overflow-y-auto">
          {{#each this.groups key="route" as |group|}}
            <div>
              <h3 class="text-xs font-semibold text-muted-foreground mb-2">
                {{group.heading}}
              </h3>
              {{#each group.rows key="id" as |row|}}
                {{#let (eq this.selectedIndex row.index) as |isSelected|}}
                  <button
                    type="button"
                    class={{cn
                      "w-full flex items-center gap-3 p-3 rounded-md text-left transition-all border-2"
                      (if
                        isSelected
                        "bg-primary text-primary-foreground border-primary shadow-sm"
                        "border-transparent hover:bg-muted hover:border-border"
                      )
                    }}
                    {{on "click" (fn this.open row.index)}}
                    {{scrollIntoViewWhen isSelected}}
                  >
                    <group.icon
                      class={{cn
                        "h-4 w-4"
                        (if
                          isSelected
                          "text-primary-foreground"
                          "text-muted-foreground"
                        )
                      }}
                    />
                    <div class="flex-1">
                      <div class="font-medium">{{row.primaryText}}</div>
                      <div class="text-xs text-muted-foreground">
                        {{row.secondaryText}}
                      </div>
                    </div>
                    {{#if (lt row.index 10)}}
                      <kbd
                        class={{cn
                          "px-2 py-1 text-xs rounded font-mono"
                          (if
                            isSelected
                            "bg-primary-foreground text-primary"
                            "bg-muted text-muted-foreground"
                          )
                        }}
                      >
                        {{row.index}}
                      </kbd>
                    {{/if}}
                  </button>
                {{/let}}
              {{/each}}
            </div>
          {{/each}}
        </div>
      {{else if this.isComplete}}
        <div class="text-center text-muted-foreground text-sm">
          Keine Ergebnisse für ID
          {{this.value}}
        </div>
      {{/if}}

      {{#if (gt this.totalResults 0)}}
        <div class="text-xs text-muted-foreground text-center">
          ↑↓ oder 0–9 zum Auswählen • Enter zum Öffnen
        </div>
      {{/if}}
    </div>
  </template>
}

export default class QuickFindModal extends Component {
  @service declare ui: UiService;

  setOpen = (open: boolean) => {
    this.ui.quickFindOpen = open;
  };

  close = () => this.setOpen(false);

  <template>
    <Dialog @open={{this.ui.quickFindOpen}} @onOpenChange={{this.setOpen}}>
      <DialogContent @class="sm:max-w-2xl">
        <DialogHeader>
          <DialogTitle>Schnellsuche</DialogTitle>
          <DialogDescription>
            4-stellige ID eingeben, um Kund:innen, Gegenstände, Leihvorgänge und
            Reservierungen zu durchsuchen
          </DialogDescription>
        </DialogHeader>
        <QuickFindBody @onClose={{this.close}} />
      </DialogContent>
    </Dialog>
  </template>
}
