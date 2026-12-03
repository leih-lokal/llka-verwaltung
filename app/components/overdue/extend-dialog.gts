/**
 * Extend Dialog
 * Dialog for extending rental deadline with quick +7/+14 day buttons or custom date
 */
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { type Registry as Services, service } from '@ember/service';
import { t } from 'ember-intl';
import { or, not } from 'ember-truth-helpers';
import { Button } from '@/components/ui/button';
import { Calendar } from '@/components/ui/calendar';
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog';
import { Label } from '@/components/ui/label';
import {
  Popover,
  PopoverContent,
  PopoverTrigger,
} from '@/components/ui/popover';
import { collections } from '@/lib/pocketbase/client';
import {
  dateToLocalString,
  formatDate,
  formatFullName,
} from '@/lib/utils/formatting';
import { extendedDueDate } from '@/lib/utils/rental-extension';
import type ToastService from '@/services/toast';
import type { RentalExpanded } from '@/types';
import CalendarIcon from '~icons/lucide/calendar';

export interface ExtendDialogSignature {
  Args: {
    /** Whether the dialog is shown */
    open: boolean;
    /** Called with false to close the dialog */
    onOpenChange: (open: boolean) => void;
    /** The rental to extend */
    rental: RentalExpanded;
    /** Called after the new due date is saved */
    onSuccess: () => void;
  };
}

const isPast = (date: Date) => date < new Date();

export class ExtendDialog extends Component<ExtendDialogSignature> {
  @service declare intl: Services['intl'];
  @service declare toast: ToastService;

  @tracked isSubmitting = false;
  @tracked selectedDate: Date | undefined;

  get customerName() {
    const customer = this.args.rental.expand?.customer;
    return customer
      ? formatFullName(customer.firstname, customer.lastname)
      : this.intl.t('overdue.card.unknown-customer');
  }

  get selectedDateText() {
    return this.selectedDate
      ? formatDate(dateToLocalString(this.selectedDate))
      : this.intl.t('overdue.extend.choose-date');
  }

  selectDate = (value: unknown) => {
    this.selectedDate = value instanceof Date ? value : undefined;
  };

  private save = async (newExpectedDateStr: string) => {
    try {
      this.isSubmitting = true;
      await collections.rentals().update(this.args.rental.id, {
        expected_on: newExpectedDateStr,
        extended_on: dateToLocalString(new Date()),
      });
      this.toast.success(
        this.intl.t('overdue.extend.success', {
          date: formatDate(newExpectedDateStr),
        }),
      );
      this.args.onSuccess();
      this.args.onOpenChange(false);
    } catch (err) {
      console.error('Error extending rental:', err);
      this.toast.error(
        (err instanceof Error && err.message) ||
          this.intl.t('overdue.extend.error'),
      );
    } finally {
      if (!isDestroying(this) && !isDestroyed(this)) this.isSubmitting = false;
    }
  };

  handleQuickExtend = (days: number) => {
    // From today if already overdue, otherwise from the current due date
    void this.save(extendedDueDate(this.args.rental.expected_on, days));
  };

  handleCustomExtend = () => {
    if (!this.selectedDate) {
      this.toast.error(this.intl.t('overdue.extend.no-date'));
      return;
    }
    void this.save(dateToLocalString(this.selectedDate));
  };

  close = () => this.args.onOpenChange(false);

  <template>
    <Dialog @open={{@open}} @onOpenChange={{@onOpenChange}}>
      <DialogContent @class="sm:max-w-md">
        <DialogHeader>
          <DialogTitle>{{t "overdue.extend.title"}}</DialogTitle>
          <DialogDescription>
            {{t "overdue.extend.description" name=this.customerName}}
          </DialogDescription>
        </DialogHeader>

        <div class="space-y-4 py-4">
          <div class="space-y-2 rounded-lg bg-muted p-3 text-sm">
            <div class="flex justify-between">
              <span class="text-muted-foreground">{{t
                  "overdue.extend.current-due"
                }}</span>
              <span class="font-medium">{{formatDate
                  @rental.expected_on
                }}</span>
            </div>
            <div class="flex justify-between">
              <span class="text-muted-foreground">{{t
                  "overdue.extend.items"
                }}</span>
              <span class="font-medium">{{@rental.items.length}}</span>
            </div>
          </div>

          <div class="space-y-2">
            <Label>{{t "overdue.extend.quick"}}</Label>
            <p class="text-xs text-muted-foreground">
              {{t "overdue.extend.quick-hint"}}
            </p>
            <div class="flex gap-2">
              <Button
                @variant="outline"
                @disabled={{this.isSubmitting}}
                @class="flex-1"
                {{on "click" (fn this.handleQuickExtend 7)}}
              >
                {{t "overdue.extend.plus-days" days=7}}
              </Button>
              <Button
                @variant="outline"
                @disabled={{this.isSubmitting}}
                @class="flex-1"
                {{on "click" (fn this.handleQuickExtend 14)}}
              >
                {{t "overdue.extend.plus-days" days=14}}
              </Button>
            </div>
          </div>

          <div class="space-y-2">
            <Label>{{t "overdue.extend.custom-date"}}</Label>
            <Popover>
              <PopoverTrigger @asChild={{true}} as |trigger|>
                <Button
                  @variant="outline"
                  @class="w-full justify-start text-left font-normal"
                  @disabled={{this.isSubmitting}}
                  {{trigger.modifiers}}
                >
                  <CalendarIcon class="mr-2 h-4 w-4" />
                  {{this.selectedDateText}}
                </Button>
              </PopoverTrigger>
              <PopoverContent @class="w-auto p-0" @align="start">
                <Calendar
                  @mode="single"
                  @selected={{this.selectedDate}}
                  @onSelect={{this.selectDate}}
                  @disabled={{isPast}}
                />
              </PopoverContent>
            </Popover>
          </div>
        </div>

        <DialogFooter>
          <Button
            @variant="ghost"
            @disabled={{this.isSubmitting}}
            {{on "click" this.close}}
          >
            {{t "overdue.extend.cancel"}}
          </Button>
          <Button
            @disabled={{or this.isSubmitting (not this.selectedDate)}}
            {{on "click" this.handleCustomExtend}}
          >
            {{#if this.isSubmitting}}
              {{t "overdue.extend.submitting"}}
            {{else}}
              {{t "overdue.extend.submit"}}
            {{/if}}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  </template>
}
