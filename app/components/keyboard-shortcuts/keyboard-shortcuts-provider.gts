/**
 * Global two-key shortcuts (hooks/use-keyboard-shortcuts.tsx in the React
 * app): a document keydown listener with a two-step state machine, plus the
 * hint shown while the second key is awaited.
 */

import { service } from '@ember/service';
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';

import KeyboardShortcutToast from '@/components/keyboard-shortcuts/keyboard-shortcut-toast';
import { onDocumentKeydown } from '@/lib/keyboard-shortcuts/dom-modifiers';
import { shouldIgnoreShortcutKey } from '@/lib/keyboard-shortcuts/input-detection';
import { getShortcutsForKey } from '@/lib/keyboard-shortcuts/shortcut-registry';

import type { ShortcutOption } from '@/components/keyboard-shortcuts/keyboard-shortcut-toast';
import type GlobalSequentialModeService from '@/services/global-sequential-mode';
import type GlobalShortcutsService from '@/services/global-shortcuts';
import type ToastService from '@/services/toast';
import type UiService from '@/services/ui';

const SEQUENCE_TIMEOUT = 2000;
const DOUBLE_SHIFT_TIMEOUT = 300;

interface WaitingState {
  firstKey: string;
  timestamp: number;
  options: ShortcutOption[];
}

export default class KeyboardShortcutsProvider extends Component {
  @service declare ui: UiService;
  @service declare toast: ToastService;
  @service('global-shortcuts') declare shortcuts: GlobalShortcutsService;
  @service('global-sequential-mode') declare seq: GlobalSequentialModeService;

  @tracked waiting: WaitingState | null = null;

  lastShiftPress = 0;
  timeout: ReturnType<typeof setTimeout> | null = null;

  willDestroy() {
    super.willDestroy();
    if (this.timeout) clearTimeout(this.timeout);
  }

  resetSequence = () => {
    this.waiting = null;
    if (this.timeout) {
      clearTimeout(this.timeout);
      this.timeout = null;
    }
  };

  handleKeyDown = (event: KeyboardEvent) => {
    if (!this.shortcuts.singleKeyEnabled || shouldIgnoreShortcutKey(event)) {
      return;
    }

    if (event.ctrlKey || event.metaKey || event.altKey) return;

    const key = event.key.toLowerCase();
    const waiting = this.waiting;

    if (key === 'escape' && waiting) {
      event.preventDefault();
      this.resetSequence();
      return;
    }

    if (key === 'shift') {
      const now = Date.now();
      if (now - this.lastShiftPress < DOUBLE_SHIFT_TIMEOUT) {
        event.preventDefault();
        this.ui.commandMenuOpen = true;
        this.lastShiftPress = 0;
      } else {
        this.lastShiftPress = now;
      }
      return;
    }

    this.lastShiftPress = 0;

    if (!waiting) {
      const shortcuts = getShortcutsForKey(key);
      if (shortcuts.length === 0) return;

      event.preventDefault();
      this.waiting = {
        firstKey: key,
        timestamp: Date.now(),
        options: shortcuts.map((shortcut) => ({
          key: shortcut.sequence[1],
          description: shortcut.description,
        })),
      };
      this.timeout = setTimeout(this.resetSequence, SEQUENCE_TIMEOUT);
      return;
    }

    const { firstKey, timestamp } = waiting;
    if (Date.now() - timestamp > SEQUENCE_TIMEOUT) {
      this.resetSequence();
      return;
    }

    const match = getShortcutsForKey(firstKey).find(
      (shortcut) => shortcut.sequence[1] === key,
    );
    event.preventDefault();
    this.resetSequence();

    if (!match) {
      this.toast.error(
        `Unbekannter Shortcut: ${firstKey.toUpperCase()} → ${key.toUpperCase()}`,
        { timeout: 2000 },
      );
      return;
    }

    try {
      // a chord to a page the Ember router lacks does nothing, toast included
      let handled = true;
      match.handler({
        router: {
          push: (path) => {
            handled = this.shortcuts.push(path);
          },
        },
        setCommandMenuOpen: (open) => (this.ui.commandMenuOpen = open),
        setQuickFindOpen: (open) => (this.ui.quickFindOpen = open),
        setSequentialModeOpen: this.seq.setOpen,
        setIdentityPickerOpen: this.shortcuts.setIdentityPickerOpen,
      });
      if (handled) this.toast.success(match.description, { timeout: 2000 });
    } catch (error) {
      console.error('Shortcut handler error:', error);
      this.toast.error('Shortcut fehlgeschlagen');
    }
  };

  <template>
    <span hidden {{onDocumentKeydown this.handleKeyDown}}></span>
    {{#if this.waiting}}
      {{! the toast service takes text only, so this box stands in for the sonner toast at bottom-left }}
      <div
        class="fixed bottom-6 left-6 z-[999999999] w-[356px] border bg-popover text-popover-foreground p-4 text-[13px] shadow-lg"
        role="status"
      >
        <KeyboardShortcutToast
          @firstKey={{this.waiting.firstKey}}
          @availableOptions={{this.waiting.options}}
        />
      </div>
    {{/if}}
  </template>
}
