import { modifier } from 'ember-modifier';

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
 * In-memory version of buildCustomerSearchFilter plus the pickers' sort and
 * limit: digits match the iid exactly; otherwise first or last name contains
 * the term, and "First Last" also matches both names in either order.
 */
export function searchCustomers(
  customers: Customer[],
  term: string,
): Customer[] {
  if (/^\d+$/.test(term)) {
    const iid = parseInt(term, 10);
    return customers.filter((c) => c.iid === iid).slice(0, 20);
  }

  const contains = (value: string | undefined, part: string) =>
    (value ?? '').toLowerCase().includes(part.toLowerCase());

  const trimmed = term.trim();
  const [first, ...rest] = trimmed.split(/\s+/);
  const last = rest.join(' ');

  return customers
    .filter(
      (c) =>
        (trimmed.includes(' ') &&
          ((contains(c.firstname, first) && contains(c.lastname, last)) ||
            (contains(c.firstname, last) && contains(c.lastname, first)))) ||
        contains(c.firstname, trimmed) ||
        contains(c.lastname, trimmed),
    )
    .sort(
      (a, b) =>
        a.lastname.localeCompare(b.lastname) ||
        a.firstname.localeCompare(b.firstname),
    )
    .slice(0, 20);
}
