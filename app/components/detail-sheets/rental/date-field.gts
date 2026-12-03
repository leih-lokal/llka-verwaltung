import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { on } from '@ember/modifier';
import { Button } from '@/components/ui/button';
import { Calendar } from '@/components/ui/calendar';
import { Input } from '@/components/ui/input';
import {
  Popover,
  PopoverContent,
  PopoverTrigger,
} from '@/components/ui/popover';
import { dateToLocalString, localStringToDate } from '@/lib/utils/formatting';
import type { DateRange } from '@/components/ui/calendar';
import CalendarIcon from '~icons/lucide/calendar';
import { currentLocale } from '@/lib/i18n';

const START_MONTH = new Date(2020, 0);
const END_MONTH = new Date(2030, 11);

function stringToDate(dateString: string | undefined): Date | undefined {
  if (!dateString) return undefined;
  const date = localStringToDate(dateString);
  return isNaN(date.getTime()) ? undefined : date;
}

interface DateFieldSignature {
  Args: {
    id: string;
    /** YYYY-MM-DD or '' */
    value: string;
    onChange: (value: string) => void;
  };
}

/** Read-only date input with a calendar popover. */
class DateField extends Component<DateFieldSignature> {
  @tracked open = false;

  get date() {
    return stringToDate(this.args.value);
  }

  get display() {
    return (
      this.date?.toLocaleDateString(currentLocale(), {
        day: '2-digit',
        month: 'long',
        year: 'numeric',
      }) ?? ''
    );
  }

  setOpen = (open: boolean) => {
    this.open = open;
  };

  show = () => {
    this.open = true;
  };

  select = (date: Date | DateRange | undefined) => {
    this.args.onChange(date instanceof Date ? dateToLocalString(date) : '');
    this.open = false;
  };

  closeOnEscape = (event: KeyboardEvent) => {
    if (event.key !== 'Escape') return;
    event.stopPropagation();
    this.open = false;
  };

  <template>
    <div class="relative flex-1">
      <Input
        id={{@id}}
        value={{this.display}}
        placeholder="Tag auswählen..."
        @class="bg-background pr-10 cursor-pointer"
        readonly
        {{on "click" this.show}}
      />
      <Popover @open={{this.open}} @onOpenChange={{this.setOpen}}>
        <PopoverTrigger @asChild={{true}} as |trigger|>
          <Button
            @type="button"
            @variant="ghost"
            @class="absolute top-1/2 right-2 size-6 -translate-y-1/2"
            {{trigger.modifiers}}
          >
            <CalendarIcon class="size-3.5" />
            <span class="sr-only">Datum auswählen</span>
          </Button>
        </PopoverTrigger>
        <PopoverContent
          @class="w-auto overflow-hidden p-0"
          @align="end"
          @sideOffset={{10}}
          {{on "keydown" this.closeOnEscape}}
        >
          <Calendar
            @mode="single"
            @selected={{this.date}}
            @captionLayout="dropdown"
            @startMonth={{START_MONTH}}
            @endMonth={{END_MONTH}}
            @onSelect={{this.select}}
          />
        </PopoverContent>
      </Popover>
    </div>
  </template>
}

export { DateField };
