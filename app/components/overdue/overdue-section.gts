/**
 * Overdue Section
 * Collapsible section for a severity level of overdue rentals
 */
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import { t } from 'ember-intl';
import { OverdueRentalCard } from '@/components/overdue/overdue-rental-card';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card';
import type { OverdueSeverity } from '@/lib/utils/overdue';
import type { RentalExpanded } from '@/types';
import ChevronDownIcon from '~icons/lucide/chevron-down';
import ChevronUpIcon from '~icons/lucide/chevron-up';

export interface OverdueSectionSignature {
  Args: {
    /** Section heading */
    title: string;
    /** Line under the heading */
    description: string;
    /** Rentals of this severity */
    rentals: RentalExpanded[];
    /** Severity bucket; sets the colours */
    variant: OverdueSeverity;
    /** Called after a rental of the section was extended */
    onRentalUpdated: () => void;
  };
}

const variantStyles: Record<
  OverdueSeverity,
  { border: string; badge: string }
> = {
  severely_critical: {
    border: 'border-red-300 dark:border-red-800',
    badge: 'bg-red-600',
  },
  critical: {
    border: 'border-orange-300 dark:border-orange-800',
    badge: 'bg-orange-600',
  },
  overdue: {
    border: 'border-yellow-300 dark:border-yellow-800',
    badge: 'bg-yellow-600',
  },
  due_today: {
    border: 'border-blue-300 dark:border-blue-800',
    badge: 'bg-blue-600',
  },
  due_soon: {
    border: 'border-gray-300 dark:border-gray-800',
    badge: 'bg-gray-600',
  },
};

export class OverdueSection extends Component<OverdueSectionSignature> {
  // As in React: the state starts from the count at first render, so a
  // section that was empty then stays collapsed when rentals arrive.
  @tracked isExpanded: boolean;

  constructor(owner: Owner, args: OverdueSectionSignature['Args']) {
    super(owner, args);
    this.isExpanded = args.rentals.length > 0;
  }

  get styles() {
    return variantStyles[this.args.variant];
  }

  toggle = () => (this.isExpanded = !this.isExpanded);

  <template>
    {{#if @rentals.length}}
      <Card @class="{{this.styles.border}} border-2">
        <CardHeader>
          <div class="flex items-center justify-between">
            <div class="flex items-center gap-3">
              <CardTitle @class="text-xl">{{@title}}</CardTitle>
              <Badge @class="{{this.styles.badge}} text-white">
                {{@rentals.length}}
              </Badge>
            </div>
            <Button
              @variant="ghost"
              @size="sm"
              aria-label={{if
                this.isExpanded
                (t "overdue.collapse")
                (t "overdue.expand")
              }}
              aria-expanded={{if this.isExpanded "true" "false"}}
              {{on "click" this.toggle}}
            >
              {{#if this.isExpanded}}
                <ChevronUpIcon class="h-5 w-5" />
              {{else}}
                <ChevronDownIcon class="h-5 w-5" />
              {{/if}}
            </Button>
          </div>
          <CardDescription>{{@description}}</CardDescription>
        </CardHeader>

        {{#if this.isExpanded}}
          <CardContent>
            <div class="space-y-3">
              {{#each @rentals key="id" as |rental|}}
                <OverdueRentalCard
                  @rental={{rental}}
                  @variant={{@variant}}
                  @onUpdated={{@onRentalUpdated}}
                />
              {{/each}}
            </div>
          </CardContent>
        {{/if}}
      </Card>
    {{/if}}
  </template>
}
