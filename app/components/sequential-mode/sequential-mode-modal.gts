/**
 * Sequential Mode Modal
 * Main container for the keyboard-driven rental flow
 */

import { service } from '@ember/service';
import Component from '@glimmer/component';
import { eq, lt } from 'ember-truth-helpers';

import CustomerStep from '@/components/sequential-mode/customer-step';
import FinalizeStep from '@/components/sequential-mode/finalize-step';
import ItemsStep from '@/components/sequential-mode/items-step';
import SummaryStep from '@/components/sequential-mode/summary-step';
import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog';
import {
  onDocumentKeydown,
  trapFocus,
} from '@/lib/keyboard-shortcuts/dom-modifiers';
import { cn } from '@/lib/utils';

import type GlobalSequentialModeService from '@/services/global-sequential-mode';
import type { SequentialModeStep } from '@/services/global-sequential-mode';
import type UiService from '@/services/ui';
import type { TOC } from '@ember/component/template-only';

import CheckCircle2 from '~icons/lucide/circle-check';

const STEPS = [
  { num: 1, label: 'Nutzer', last: false },
  { num: 2, label: 'Artikel', last: false },
  { num: 3, label: 'Finalisieren', last: false },
  { num: 4, label: 'Fertig', last: true },
];

const ProgressIndicator: TOC<{ Args: { currentStep: SequentialModeStep } }> =
  <template>
    <div class="flex items-center justify-center gap-3 mb-6">
      {{#each STEPS as |step|}}
        <div class="flex items-center gap-3">
          <div
            class={{cn
              "flex items-center justify-center w-10 h-10 rounded-full font-semibold transition-all"
              (if
                (eq step.num @currentStep)
                "bg-primary text-primary-foreground scale-110 shadow-lg"
                (if
                  (lt step.num @currentStep)
                  "bg-green-600 text-white"
                  "bg-muted text-muted-foreground"
                )
              )
            }}
          >
            {{#if (lt step.num @currentStep)}}
              <CheckCircle2 class="h-5 w-5" />
            {{else}}
              {{step.num}}
            {{/if}}
          </div>
          <span
            class={{cn
              "text-sm font-medium transition-all"
              (if
                (eq step.num @currentStep)
                "text-foreground font-semibold"
                "text-muted-foreground"
              )
            }}
          >
            {{step.label}}
          </span>
          {{#unless step.last}}
            <div
              class={{cn
                "h-0.5 w-12 transition-all"
                (if (lt step.num @currentStep) "bg-green-600" "bg-border")
              }}
            ></div>
          {{/unless}}
        </div>
      {{/each}}
    </div>
  </template>;

const KeyboardHints: TOC<{ Args: { step: SequentialModeStep } }> = <template>
  {{#unless (eq @step 4)}}
    <div
      class="border-t pt-4 mt-6 flex items-center justify-center gap-6 text-sm text-muted-foreground"
    >
      <div class="flex items-center gap-2">
        <kbd class="px-2 py-1 bg-muted rounded text-xs font-mono">↵</kbd>
        <span>Weiter</span>
      </div>
      {{#unless (eq @step 1)}}
        <div class="flex items-center gap-2">
          <kbd class="px-2 py-1 bg-muted rounded text-xs font-mono">←</kbd>
          <span>Zurück</span>
        </div>
      {{/unless}}
      <div class="flex items-center gap-2">
        <kbd class="px-2 py-1 bg-muted rounded text-xs font-mono">ESC</kbd>
        <span>Abbrechen</span>
      </div>
    </div>
  {{/unless}}
</template>;

const STEP_TITLES: Record<SequentialModeStep, string> = {
  1: 'Nutzer auswählen',
  2: 'Artikel hinzufügen',
  3: 'Rückgabe & Bestätigung',
  4: 'Pfand notieren',
};

export default class SequentialModeModal extends Component {
  @service declare ui: UiService;
  @service('global-sequential-mode') declare seq: GlobalSequentialModeService;

  get stepTitle() {
    return STEP_TITLES[this.seq.step];
  }

  handleKeyDown = (event: KeyboardEvent) => {
    const { step } = this.seq;
    if (event.key === 'Escape') {
      event.preventDefault();
      this.seq.setOpen(false);
    } else if (event.key === 'Backspace' && step > 1 && step < 4) {
      const tagName = document.activeElement?.tagName;
      if (tagName !== 'INPUT' && tagName !== 'TEXTAREA') {
        event.preventDefault();
        this.seq.goBack();
      }
    }
  };

  <template>
    <Dialog
      @open={{this.ui.sequentialModeOpen}}
      @onOpenChange={{this.seq.setOpen}}
    >
      <DialogContent
        @class="sm:max-w-7xl h-[85vh] flex flex-col p-8"
        @showCloseButton={{false}}
        {{onDocumentKeydown this.handleKeyDown}}
        {{trapFocus}}
      >
        <DialogHeader @class="shrink-0">
          <DialogTitle @class="text-3xl font-bold text-center mb-2">
            {{this.stepTitle}}
          </DialogTitle>
          <ProgressIndicator @currentStep={{this.seq.step}} />
        </DialogHeader>

        <div class="flex-1 min-h-0 overflow-y-auto">
          {{#if (eq this.seq.step 1)}}
            <CustomerStep />
          {{else if (eq this.seq.step 2)}}
            <ItemsStep />
          {{else if (eq this.seq.step 3)}}
            <FinalizeStep />
          {{else}}
            <SummaryStep />
          {{/if}}
        </div>

        <KeyboardHints @step={{this.seq.step}} />
      </DialogContent>
    </Dialog>
  </template>
}
