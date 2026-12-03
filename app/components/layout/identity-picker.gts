/**
 * Identity Picker Component
 * Allows operators to set their employee shortcode for auto-filling rental forms
 */

import { t } from 'ember-intl';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { service } from '@ember/service';
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { eq } from 'ember-truth-helpers';

import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import {
  Popover,
  PopoverContent,
  PopoverTrigger,
} from '@/components/ui/popover';
import { autofocus } from '@/lib/keyboard-shortcuts/dom-modifiers';
import { cn } from '@/lib/utils';

import type GlobalShortcutsService from '@/services/global-shortcuts';
import type UiService from '@/services/ui';

import Check from '~icons/lucide/check';
import User from '~icons/lucide/user';
import X from '~icons/lucide/x';

class IdentityPickerBody extends Component<{
  Args: { onClose: () => void };
}> {
  @service declare ui: UiService;

  @tracked inputValue = '';

  get trimmedInput() {
    return this.inputValue.trim();
  }

  get filteredHistory() {
    return this.ui.recentIdentities.filter((identity) =>
      identity.toLowerCase().includes(this.inputValue.toLowerCase()),
    );
  }

  handleInput = (event: Event) => {
    this.inputValue = (event.target as HTMLInputElement).value;
  };

  handleSelectIdentity = (identity: string) => {
    this.ui.setIdentity(identity);
    this.args.onClose();
  };

  handleSubmitInput = () => {
    if (this.trimmedInput) this.handleSelectIdentity(this.trimmedInput);
  };

  handleKeyDown = (event: KeyboardEvent) => {
    if (event.key === 'Enter') {
      event.preventDefault();
      this.handleSubmitInput();
    }
  };

  handleClear = () => {
    this.ui.setIdentity(null);
    this.ui.recentIdentities = [];
    this.args.onClose();
  };

  <template>
    <div class="space-y-3">
      <div class="space-y-1">
        <h4 class="font-semibold text-sm">{{t "identity.title"}}</h4>
        <p class="text-xs text-muted-foreground">
          {{t "identity.description"}}
        </p>
      </div>

      <div class="space-y-2">
        <Input
          @type="text"
          @class="h-8 text-sm"
          placeholder={{t "identity.placeholder"}}
          aria-label={{t "identity.input-label"}}
          value={{this.inputValue}}
          {{on "input" this.handleInput}}
          {{on "keydown" this.handleKeyDown}}
          {{autofocus}}
        />
        {{#if this.trimmedInput}}
          <Button
            @size="sm"
            @class="w-full h-7 text-xs"
            {{on "click" this.handleSubmitInput}}
          >
            <Check class="h-3 w-3 mr-1" />
            {{t "identity.set-as" name=this.trimmedInput}}
          </Button>
        {{/if}}
      </div>

      {{#if this.filteredHistory.length}}
        <div class="space-y-1.5">
          <p class="text-xs font-medium text-muted-foreground">{{t
              "identity.recent"
            }}</p>
          <div class="space-y-1">
            {{#each this.filteredHistory as |identity|}}
              <button
                type="button"
                class={{cn
                  "w-full flex items-center justify-between px-2 py-1.5 rounded text-sm transition-colors"
                  (if
                    (eq this.ui.currentIdentity identity)
                    "bg-primary text-primary-foreground"
                    "hover:bg-muted"
                  )
                }}
                {{on "click" (fn this.handleSelectIdentity identity)}}
              >
                <span class="font-mono">{{identity}}</span>
                {{#if (eq this.ui.currentIdentity identity)}}
                  <Check class="h-3.5 w-3.5" />
                {{/if}}
              </button>
            {{/each}}
          </div>
        </div>
      {{/if}}

      {{#if this.ui.currentIdentity}}
        <Button
          @variant="outline"
          @size="sm"
          @class="w-full h-7 text-xs"
          {{on "click" this.handleClear}}
        >
          <X class="h-3 w-3 mr-1" />
          {{t "identity.reset"}}
        </Button>
      {{/if}}
    </div>
  </template>
}

export default class IdentityPicker extends Component {
  @service declare ui: UiService;
  @service('global-shortcuts') declare shortcuts: GlobalShortcutsService;

  close = () => this.shortcuts.setIdentityPickerOpen(false);

  <template>
    <Popover
      @open={{this.shortcuts.identityPickerOpen}}
      @onOpenChange={{this.shortcuts.setIdentityPickerOpen}}
    >
      <PopoverTrigger @asChild={{true}} as |trigger|>
        <Button
          @variant={{if this.ui.currentIdentity "default" "outline"}}
          @size="sm"
          @class="h-7 gap-1.5 text-xs"
          {{trigger.modifiers}}
        >
          <User class="h-3.5 w-3.5" />
          {{#if this.ui.currentIdentity}}
            <Badge
              @variant="secondary"
              @class="px-1.5 py-0 h-5 text-xs font-mono"
            >
              {{this.ui.currentIdentity}}
            </Badge>
          {{else}}
            <span>{{t "identity.who-are-you"}}</span>
          {{/if}}
        </Button>
      </PopoverTrigger>
      <PopoverContent @class="w-64 p-3" @align="end">
        <IdentityPickerBody @onClose={{this.close}} />
      </PopoverContent>
    </Popover>
  </template>
}
