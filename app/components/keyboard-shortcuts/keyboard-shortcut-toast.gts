/**
 * Visual feedback component for keyboard shortcut sequences
 * Shows when first key is pressed, displays available options
 */

import type { TOC } from '@ember/component/template-only';

import ArrowRight from '~icons/lucide/arrow-right';
import Keyboard from '~icons/lucide/keyboard';

export interface ShortcutOption {
  key: string;
  description: string;
}

interface KeyboardShortcutToastSignature {
  Args: {
    firstKey: string;
    availableOptions?: ShortcutOption[];
  };
}

const upper = (value: string) => value.toUpperCase();

const KeyboardShortcutToast: TOC<KeyboardShortcutToastSignature> = <template>
  <div class="flex flex-col gap-2 min-w-[200px]">
    <div class="flex items-center gap-2">
      <Keyboard class="h-4 w-4" />
      <div class="flex items-center gap-1 font-mono font-semibold">
        <kbd class="px-2 py-1 bg-muted border border-border rounded">
          {{upper @firstKey}}
        </kbd>
        <ArrowRight class="h-3 w-3 text-muted-foreground" />
        <span class="text-muted-foreground">?</span>
      </div>
    </div>

    {{#if @availableOptions.length}}
      <div class="text-xs space-y-1 pl-6">
        {{#each @availableOptions key="key" as |entry|}}
          <div class="flex items-center gap-2">
            <kbd
              class="px-1.5 py-0.5 bg-muted border border-border rounded font-mono"
            >
              {{upper entry.key}}
            </kbd>
            <span class="text-muted-foreground">{{entry.description}}</span>
          </div>
        {{/each}}
      </div>
    {{/if}}

    <div class="text-xs text-muted-foreground pl-6">
      Drücke
      <kbd class="px-1 py-0.5 bg-muted border border-border rounded">
        ESC
      </kbd>
      zum Abbrechen
    </div>
  </div>
</template>;

export default KeyboardShortcutToast;
