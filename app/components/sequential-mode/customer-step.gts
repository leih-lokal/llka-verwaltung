/**
 * Sequential Mode - Step 1: Customer Selection
 * Large search interface for selecting a customer
 */

import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { guidFor } from '@ember/object/internals';
import { service } from '@ember/service';
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { and, eq } from 'ember-truth-helpers';

import { Input } from '@/components/ui/input';
import {
  autofocus,
  scrollIntoViewWhen,
} from '@/lib/keyboard-shortcuts/dom-modifiers';
import { cn } from '@/lib/utils';

import type DbService from '@/services/db';
import type GlobalSequentialModeService from '@/services/global-sequential-mode';
import type { Customer } from '@/types';

import Loader2 from '~icons/lucide/loader-circle';
import User from '~icons/lucide/user';

const contains = (value: string | undefined, term: string) =>
  (value ?? '').toLowerCase().includes(term.toLowerCase());

/** In-memory version of the PocketBase filter the React step builds. */
function matchesCustomer(customer: Customer, query: string): boolean {
  if (/^\d+$/.test(query)) {
    return (
      customer.iid === parseInt(query, 10) ||
      contains(customer.firstname, query) ||
      contains(customer.lastname, query) ||
      contains(customer.email, query)
    );
  }

  const trimmed = query.trim();
  if (trimmed.includes(' ')) {
    const parts = trimmed.split(/\s+/);
    const first = parts[0] ?? '';
    const last = parts.slice(1).join(' ');
    if (
      (contains(customer.firstname, first) &&
        contains(customer.lastname, last)) ||
      (contains(customer.firstname, last) && contains(customer.lastname, first))
    ) {
      return true;
    }
  }
  return (
    contains(customer.firstname, trimmed) ||
    contains(customer.lastname, trimmed) ||
    contains(customer.email, trimmed)
  );
}

function padIid(iid: number | undefined) {
  return String(iid).padStart(4, '0');
}

export default class CustomerStep extends Component {
  @service declare db: DbService;
  @service('global-sequential-mode') declare seq: GlobalSequentialModeService;

  @tracked searchQuery = '';
  @tracked selectedIndex = 0;
  // the mock db answers synchronously, so the spinner never shows
  isSearching = false;

  listboxId = `${guidFor(this)}-listbox`;

  optionId = (index: number) => `${this.listboxId}-option-${index}`;

  get results(): Customer[] {
    const query = this.searchQuery;
    if (query.length < 2) return [];

    const isNumeric = /^\d+$/.test(query);
    return this.db.customers
      .filter((customer) => matchesCustomer(customer, query))
      .sort((a, b) =>
        isNumeric
          ? b.iid - a.iid
          : a.lastname.localeCompare(b.lastname) ||
            a.firstname.localeCompare(b.firstname),
      )
      .slice(0, 20);
  }

  get showResults() {
    return this.results.length > 0;
  }

  get activeDescendant() {
    return this.showResults ? this.optionId(this.selectedIndex) : undefined;
  }

  get tooShort() {
    return this.searchQuery.length < 2;
  }

  handleInput = (event: Event) => {
    this.searchQuery = (event.target as HTMLInputElement).value;
    this.selectedIndex = 0;
  };

  handleKeyDown = (event: KeyboardEvent) => {
    const results = this.results;
    if (results.length === 0) return;

    if (event.key === 'ArrowDown') {
      event.preventDefault();
      this.selectedIndex = (this.selectedIndex + 1) % results.length;
    } else if (event.key === 'ArrowUp') {
      event.preventDefault();
      this.selectedIndex =
        (this.selectedIndex - 1 + results.length) % results.length;
    } else if (event.key === 'Enter') {
      event.preventDefault();
      const customer = results[this.selectedIndex];
      if (customer) this.handleSelectCustomer(customer);
    }
  };

  handleSelectCustomer = (customer: Customer) => {
    this.seq.selectedCustomer = customer;
    this.seq.goNext();
  };

  <template>
    <div class="flex flex-col h-full">
      <div class="mb-6">
        <Input
          @type="text"
          @class="h-14 text-2xl border-2 border-primary/20 focus-visible:border-primary"
          role="combobox"
          aria-label="Nutzer:in suchen"
          aria-autocomplete="list"
          aria-expanded={{if this.showResults "true" "false"}}
          aria-controls={{if this.showResults this.listboxId}}
          aria-activedescendant={{this.activeDescendant}}
          placeholder="Name oder Nummer eingeben..."
          value={{this.searchQuery}}
          autocomplete="off"
          {{on "input" this.handleInput}}
          {{on "keydown" this.handleKeyDown}}
          {{autofocus}}
        />
      </div>

      <div class="flex-1 overflow-y-auto">
        {{#if this.isSearching}}
          <div class="flex items-center justify-center py-12">
            <Loader2 class="h-8 w-8 animate-spin text-muted-foreground" />
          </div>
        {{else if this.tooShort}}
          <div class="text-center py-12 text-muted-foreground">
            Tippen Sie mindestens 2 Zeichen, um zu suchen
          </div>
        {{else if this.showResults}}
          {{! template-lint-disable require-context-role }}
          <div
            id={{this.listboxId}}
            role="listbox"
            aria-label="Nutzer:innen"
            class="space-y-2"
          >
            {{#each this.results key="id" as |customer index|}}
              {{#let (eq this.selectedIndex index) as |isSelected|}}
                {{! template-lint-disable no-invalid-interactive }}
                <div
                  id={{this.optionId index}}
                  role="option"
                  aria-selected={{if isSelected "true" "false"}}
                  class={{cn
                    "p-4 rounded-lg cursor-pointer transition-all border-2"
                    (if
                      isSelected
                      "bg-primary text-primary-foreground border-primary shadow-lg scale-[1.02]"
                      "bg-muted/50 hover:bg-muted border-transparent"
                    )
                  }}
                  {{on "click" (fn this.handleSelectCustomer customer)}}
                  {{scrollIntoViewWhen isSelected}}
                >
                  <div class="flex items-center gap-4">
                    <User class="h-6 w-6 shrink-0" />
                    <div class="flex-1 min-w-0">
                      <div class="flex items-baseline gap-3 mb-1">
                        <span
                          class={{cn
                            "font-mono font-bold text-xl tabular-nums"
                            (if
                              isSelected
                              "text-primary-foreground"
                              "text-red-600"
                            )
                          }}
                        >
                          #{{padIid customer.iid}}
                        </span>
                        <span class="font-semibold text-lg truncate">
                          {{customer.firstname}}
                          {{customer.lastname}}
                        </span>
                      </div>
                      <div
                        class={{cn
                          "text-sm"
                          (if
                            isSelected
                            "text-primary-foreground/80"
                            "text-muted-foreground"
                          )
                        }}
                      >
                        {{#if customer.email}}
                          <span>{{customer.email}}</span>
                        {{/if}}
                        {{#if (and customer.phone customer.email)}}
                          <span class="mx-2">•</span>
                        {{/if}}
                        {{#if customer.phone}}
                          <span>{{customer.phone}}</span>
                        {{/if}}
                      </div>
                    </div>
                  </div>
                </div>
              {{/let}}
            {{/each}}
          </div>
        {{else}}
          <div class="text-center py-12 text-muted-foreground">
            Kein/e Nutzer:in gefunden
          </div>
        {{/if}}
      </div>
    </div>
  </template>
}
