/**
 * Opens a table row's record from the keyboard and for screen readers.
 * List rows stay clickable for the mouse; this button sits in the row's
 * primary cell (ID or name), looks like the surrounding text and carries a
 * German label such as "Ausleihe von Max Muster öffnen".
 */

import Component from '@glimmer/component';
import { on } from '@ember/modifier';
import { cn } from '@/lib/utils';

export interface RowOpenButtonSignature {
  Element: HTMLButtonElement;
  Args: {
    /** Accessible name; should contain the visible text */
    label: string;
    /** Opens the record (same action as clicking the row) */
    onOpen: () => void;
    class?: string;
  };
  Blocks: { default: [] };
}

export class RowOpenButton extends Component<RowOpenButtonSignature> {
  open = (event: Event) => {
    // The row's own click handler would open the record a second time
    event.stopPropagation();
    this.args.onOpen();
  };

  <template>
    <button
      type="button"
      aria-label={{@label}}
      class={{cn
        "cursor-pointer rounded-sm text-left outline-none focus-visible:ring-[3px] focus-visible:ring-ring/50"
        @class
      }}
      {{on "click" this.open}}
      ...attributes
    >
      {{yield}}
    </button>
  </template>
}
