import Component from '@glimmer/component';
import { on } from '@ember/modifier';
import { service } from '@ember/service';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { FormattedId } from '@/components/ui/formatted-id';
import { Label } from '@/components/ui/label';
import { cn } from '@/lib/utils';
import { formatCurrency } from '@/lib/utils/formatting';
import type { ItemAvailability } from '@/lib/rentals/sheet-availability';
import type DbService from '@/services/db';
import type { Item } from '@/types';
import MinusIcon from '~icons/lucide/minus';
import PlusIcon from '~icons/lucide/plus';
import XIcon from '~icons/lucide/x';

interface SelectedItemCardSignature {
  Args: {
    item: Item;
    copyCount: number;
    /** Copies already returned; 0 for a new rental */
    returnedCount: number;
    availability?: ItemAvailability;
    onRemove: (itemId: string) => void;
    onCopyCountChange: (itemId: string, count: number) => void;
  };
}

class SelectedItemCard extends Component<SelectedItemCardSignature> {
  @service declare db: DbService;

  get thumbnail() {
    const { item } = this.args;
    return item.images?.[0] ? this.db.itemImageUrl(item, item.images[0]) : null;
  }

  get remainingCount() {
    return this.args.copyCount - this.args.returnedCount;
  }

  get hasReturns() {
    return this.args.returnedCount > 0;
  }

  get isFullyReturned() {
    return this.hasReturns && this.args.returnedCount === this.args.copyCount;
  }

  get totalCopies() {
    return this.args.item.copies || 1;
  }

  get hasMultipleCopies() {
    return this.totalCopies > 1;
  }

  get depositPerCopy() {
    return this.args.item.deposit || 0;
  }

  get totalDeposit() {
    return this.depositPerCopy * this.args.copyCount;
  }

  get atMinimum() {
    return this.args.copyCount <= 1;
  }

  get atMaximum() {
    const { availability, copyCount } = this.args;
    return availability ? copyCount >= availability.availableCopies : false;
  }

  get severalCopies() {
    return this.args.copyCount > 1;
  }

  remove = () => this.args.onRemove(this.args.item.id);

  less = () =>
    this.args.onCopyCountChange(
      this.args.item.id,
      Math.max(1, this.args.copyCount - 1),
    );

  more = () =>
    this.args.onCopyCountChange(this.args.item.id, this.args.copyCount + 1);

  <template>
    <div
      class={{cn
        "border rounded-lg p-3 bg-muted/50"
        (if this.isFullyReturned "opacity-60 bg-muted")
      }}
    >
      <div class="flex items-start justify-between gap-3">
        <div class="flex-1 min-w-0">
          <div class="flex items-baseline gap-2 mb-1">
            <FormattedId @id={{@item.iid}} @size="md" @class="mr-2" />
            <span class="font-semibold truncate">{{@item.name}}</span>
          </div>
          <div class="flex gap-3 text-xs text-muted-foreground">
            {{#if @item.brand}}<span>Marke: {{@item.brand}}</span>{{/if}}
            {{#if @item.model}}<span>Modell: {{@item.model}}</span>{{/if}}
          </div>
        </div>
        <div
          class="w-10 h-10 shrink-0 overflow-hidden border border-border bg-muted"
        >
          {{#if this.thumbnail}}
            <img
              src={{this.thumbnail}}
              alt=""
              class="w-full h-full object-cover"
              loading="lazy"
              decoding="async"
              width="40"
              height="40"
            />
          {{/if}}
        </div>
        <Button
          @type="button"
          @variant="ghost"
          @size="sm"
          @class="shrink-0 h-8 w-8 p-0"
          title="Entfernen"
          {{on "click" this.remove}}
        >
          <XIcon class="h-4 w-4" />
        </Button>
      </div>

      {{#if this.hasMultipleCopies}}
        <div class="mt-3 pt-3 border-t flex items-center justify-between gap-4">
          <div class="flex items-center gap-3">
            <Label @class="text-xs text-muted-foreground">Anzahl:</Label>
            <div class="flex items-center gap-2">
              <Button
                @type="button"
                @variant="outline"
                @size="sm"
                @disabled={{this.atMinimum}}
                @class="h-7 w-7 p-0"
                title="Weniger"
                {{on "click" this.less}}
              >
                <MinusIcon class="h-3 w-3" />
              </Button>
              <span class="font-mono font-semibold text-sm w-8 text-center">
                {{@copyCount}}
              </span>
              <Button
                @type="button"
                @variant="outline"
                @size="sm"
                @disabled={{this.atMaximum}}
                @class="h-7 w-7 p-0"
                title="Mehr"
                {{on "click" this.more}}
              >
                <PlusIcon class="h-3 w-3" />
              </Button>
            </div>
            <span class="text-xs text-muted-foreground">
              {{#if @availability}}
                ({{@availability.availableCopies}}
                von
                {{@availability.totalCopies}}
                verfügbar)
              {{else}}
                ({{this.totalCopies}}
                Exemplare)
              {{/if}}
            </span>
          </div>
          <div class="text-sm font-medium">
            {{#if this.severalCopies}}
              <span class="text-muted-foreground text-xs mr-2">
                {{formatCurrency this.depositPerCopy}}
                ×
                {{@copyCount}}
                =
              </span>
            {{/if}}
            <span class="text-foreground">
              {{formatCurrency this.totalDeposit}}
            </span>
          </div>
        </div>
      {{else}}
        <div class="mt-2 text-sm font-medium text-foreground">
          {{formatCurrency this.depositPerCopy}}
        </div>
      {{/if}}

      {{#if this.hasReturns}}
        <div class="mt-2 pt-2 border-t">
          <Badge
            @variant="outline"
            @class="text-green-700 border-green-700 dark:text-green-400 dark:border-green-400"
          >
            {{@returnedCount}}/{{@copyCount}}
            zurückgegeben
            {{#if this.remainingCount}}
              •
              {{this.remainingCount}}
              noch aus
            {{/if}}
          </Badge>
        </div>
      {{/if}}
    </div>
  </template>
}

export { SelectedItemCard };
