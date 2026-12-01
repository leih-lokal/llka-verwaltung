/**
 * Highlight colour picker for the customer and item sheets
 * A radio group of swatches with German names and arrow-key navigation. The
 * selected swatch carries a check mark, so the selection doesn't rely on
 * colour alone.
 */

import Component from '@glimmer/component';
import type { TOC } from '@ember/component/template-only';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import {
  HIGHLIGHT_COLORS,
  HIGHLIGHT_COLOR_CLASSES,
  HIGHLIGHT_COLOR_LABELS,
} from '@/lib/constants/colors';
import { cn } from '@/lib/utils';
import type { HighlightColor } from '@/types';
import Check from '~icons/lucide/check';

/** Highlight colour value as stored in the forms ('' = none) */
export type HighlightColorValue = `${HighlightColor}` | '';

const SWATCH_BASE =
  'relative rounded-md border-2 transition-all flex items-center justify-center focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-ring';

export interface HighlightColorPickerSignature {
  Args: {
    /** Selected colour ('' or undefined = none) */
    value: HighlightColorValue | undefined;
    /** Called with the newly selected colour ('' = none) */
    onChange: (value: HighlightColorValue) => void;
    /** id of the visible label of the group */
    labelledBy: string;
    /** Size classes for each swatch, e.g. "w-10 h-10" */
    swatchClass: string;
    /** Extra classes for the group */
    class?: string;
  };
  Blocks: {
    /** Optional content of a colour's swatch, e.g. an icon */
    icon: [color: HighlightColor];
  };
}

const SelectedMark: TOC<{ Args: { checked: boolean } }> = <template>
  {{#if @checked}}
    <span
      data-state="checked"
      class="absolute -top-1.5 -right-1.5 flex size-4 items-center justify-center rounded-full bg-foreground text-background"
    >
      <Check class="size-3" stroke-width="3" aria-hidden="true" />
    </span>
  {{/if}}
</template>;

export class HighlightColorPicker extends Component<HighlightColorPickerSignature> {
  get current() {
    return (this.args.value || '') as HighlightColor | '';
  }

  get noneClass() {
    return cn(
      SWATCH_BASE,
      this.args.swatchClass,
      'bg-muted hover:bg-muted/80',
      this.current === ''
        ? 'border-primary ring-2 ring-primary/20 scale-105'
        : 'border-border hover:border-primary/50',
    );
  }

  get swatches() {
    return HIGHLIGHT_COLORS.map((color) => {
      const checked = this.current === color;
      const classes = HIGHLIGHT_COLOR_CLASSES[color];
      return {
        color,
        checked,
        label: HIGHLIGHT_COLOR_LABELS[color],
        class: cn(
          SWATCH_BASE,
          this.args.swatchClass,
          classes.swatch,
          checked ? classes.swatchChecked : classes.swatchUnchecked,
        ),
      };
    });
  }

  // Arrow keys move the focus and select, as in a native radio group
  handleKeydown = (event: KeyboardEvent) => {
    const step =
      event.key === 'ArrowRight' || event.key === 'ArrowDown'
        ? 1
        : event.key === 'ArrowLeft' || event.key === 'ArrowUp'
          ? -1
          : 0;
    if (!step) return;
    event.preventDefault();
    const radios = Array.from(
      (event.currentTarget as HTMLElement).querySelectorAll<HTMLElement>(
        '[role="radio"]',
      ),
    );
    const index = radios.indexOf(document.activeElement as HTMLElement);
    const next = radios[(index + step + radios.length) % radios.length];
    next?.focus();
    next?.click();
  };

  <template>
    <div
      role="radiogroup"
      aria-labelledby={{@labelledBy}}
      class={{cn "flex gap-2" @class}}
      {{on "keydown" this.handleKeydown}}
    >
      {{! template-lint-disable require-presentational-children }}
      <button
        type="button"
        role="radio"
        aria-checked={{if this.current "false" "true"}}
        data-state={{if this.current "unchecked" "checked"}}
        tabindex={{if this.current "-1" "0"}}
        aria-label="Keine Markierung"
        title="Keine Markierung"
        class={{this.noneClass}}
        {{on "click" (fn @onChange "")}}
      >
        <span
          aria-hidden="true"
          class="text-xs text-muted-foreground font-medium"
        >—</span>
        <SelectedMark @checked={{if this.current false true}} />
      </button>
      {{#each this.swatches key="color" as |swatch|}}
        <button
          type="button"
          role="radio"
          aria-checked={{if swatch.checked "true" "false"}}
          data-state={{if swatch.checked "checked" "unchecked"}}
          tabindex={{if swatch.checked "0" "-1"}}
          aria-label={{swatch.label}}
          title={{swatch.label}}
          class={{swatch.class}}
          {{on "click" (fn @onChange swatch.color)}}
        >
          {{yield swatch.color to="icon"}}
          <SelectedMark @checked={{swatch.checked}} />
        </button>
      {{/each}}
    </div>
  </template>
}
