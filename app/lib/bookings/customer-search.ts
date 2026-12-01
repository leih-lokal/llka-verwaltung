import {
  isDestroyed,
  isDestroying,
  registerDestructor,
} from '@ember/destroyable';
import { tracked } from '@glimmer/tracking';
import { modifier } from 'ember-modifier';

import { buildCustomerSearchFilter } from '@/lib/filters/filter-utils';
import { collections } from '@/lib/pocketbase/client';

import type { Customer } from '@/types';

/** Classes of CommandGroup in components/ui/command.gts */
export const COMMAND_GROUP_CLASS =
  'text-foreground [&_[data-cmdk-group-heading]]:text-muted-foreground overflow-hidden p-1 [&_[data-cmdk-group-heading]]:px-2 [&_[data-cmdk-group-heading]]:py-1.5 [&_[data-cmdk-group-heading]]:text-xs [&_[data-cmdk-group-heading]]:font-medium';

/**
 * Marks the first result as selected, as cmdk does, so Enter picks it.
 * CommandGroup would do this, but its destructor throws when it is removed
 * while its Command stays.
 */
export const selectFirstItem = modifier(
  (element: HTMLElement, [results]: [unknown]) => {
    // read the argument so the modifier runs again for each result list
    void results;
    const select = () =>
      element
        .querySelector('[data-slot="command-item"]')
        ?.dispatchEvent(new MouseEvent('mouseenter'));
    // Command clears its selection in a frame callback on every input event; the second frame is after that one
    requestAnimationFrame(() => requestAnimationFrame(select));
  },
);

/**
 * Customer search of the booking pickers: a 300 ms debounce, then the
 * server query of the React pickers. `owner` is the component that uses it.
 */
export class CustomerSearch {
  @tracked term = '';
  @tracked results: Customer[] = [];
  @tracked isSearching = false;

  private timer?: ReturnType<typeof setTimeout>;

  constructor(private owner: object) {
    registerDestructor(owner, () => clearTimeout(this.timer));
  }

  setTerm = (term: string) => {
    this.term = term;
    clearTimeout(this.timer);
    if (term.length < 2) {
      this.results = [];
      return;
    }
    this.timer = setTimeout(() => void this.run(term), 300);
  };

  private async run(term: string) {
    const gone = () => isDestroying(this.owner) || isDestroyed(this.owner);

    this.isSearching = true;
    try {
      const result = await collections.customers().getList<Customer>(1, 20, {
        filter: buildCustomerSearchFilter(term),
        sort: /^\d+$/.test(term) ? 'iid' : 'lastname,firstname',
      });
      // a response for an older term must not replace newer results
      if (gone() || term !== this.term) return;
      this.results = result.items;
    } catch (err) {
      console.error('Error searching customers:', err);
    } finally {
      if (!gone()) this.isSearching = false;
    }
  }
}
