/**
 * Highlight colour marker for list rows (customers, items): a coloured dot,
 * or a heart for green. The colour is also given as text (tooltip and
 * screen-reader text), so it isn't conveyed by colour alone.
 */

import Component from '@glimmer/component';
import {
  HIGHLIGHT_COLOR_LABELS,
  getHighlightColorClasses,
} from '@/lib/constants/colors';
import { cn } from '@/lib/utils';
import { HighlightColor } from '@/types';
import Heart from '~icons/lucide/heart';
import { translate } from '@/lib/i18n';

export interface HighlightMarkerSignature {
  Args: {
    color?: HighlightColor | '';
    /** What a colour means in this list (CUSTOMER_/ITEM_HIGHLIGHT_MEANINGS) */
    meanings?: Partial<Record<HighlightColor, string>>;
  };
}

export class HighlightMarker extends Component<HighlightMarkerSignature> {
  get label() {
    const color = this.args.color;
    if (!color) return '';
    const meaning = this.args.meanings?.[color];
    const name = HIGHLIGHT_COLOR_LABELS[color] ?? color;
    return meaning
      ? translate('highlight.marker-with-meaning', { color: name, meaning })
      : translate('highlight.marker', { color: name });
  }

  get isGreen() {
    return this.args.color === HighlightColor.Green;
  }

  get dotClass() {
    return cn(
      'size-3 rounded-full shrink-0',
      getHighlightColorClasses(this.args.color)?.solid ?? 'bg-blue-500',
    );
  }

  <template>
    {{#if @color}}
      <span title={{this.label}} class="inline-flex shrink-0">
        {{#if this.isGreen}}
          <Heart class="size-4 fill-green-500 text-green-500 shrink-0" />
        {{else}}
          <span aria-hidden="true" class={{this.dotClass}}></span>
        {{/if}}
        <span class="sr-only">{{this.label}}</span>
      </span>
    {{/if}}
  </template>
}
