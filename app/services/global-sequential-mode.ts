import Service, { service } from '@ember/service';
import { tracked } from '@glimmer/tracking';
import { addDays } from 'date-fns';

import type UiService from '@/services/ui';
import type { Customer, Item } from '@/types';

export type SequentialModeStep = 1 | 2 | 3 | 4;

export interface SelectedItem {
  item: Item;
  quantity: number;
}

/**
 * State of the keyboard-driven rental flow (O → O). Stands in for
 * hooks/use-sequential-mode.tsx; the open flag itself is `ui.sequentialModeOpen`.
 */
export default class GlobalSequentialModeService extends Service {
  @service declare ui: UiService;

  @tracked step: SequentialModeStep = 1;
  @tracked selectedCustomer: Customer | null = null;
  @tracked selectedItems: SelectedItem[] = [];
  @tracked pickedDate: Date | null = null;
  @tracked employee = '';

  /** Picked return date, else one week from today. */
  get expectedDate(): Date {
    return this.pickedDate ?? addDays(new Date(), 7);
  }

  get totalDeposit(): number {
    return this.selectedItems.reduce(
      (sum, { item, quantity }) => sum + (item.deposit || 0) * quantity,
      0,
    );
  }

  reset = () => {
    this.step = 1;
    this.selectedCustomer = null;
    this.selectedItems = [];
    this.pickedDate = null;
    this.employee = '';
  };

  setOpen = (open: boolean) => {
    if (!open) this.reset();
    this.ui.sequentialModeOpen = open;
  };

  goBack = () => {
    if (this.step > 1) this.step = (this.step - 1) as SequentialModeStep;
  };

  goNext = () => {
    if (this.step < 4) this.step = (this.step + 1) as SequentialModeStep;
  };

  addItem = (item: Item, quantity: number) => {
    const exists = this.selectedItems.some((each) => each.item.id === item.id);
    this.selectedItems = exists
      ? this.selectedItems.map((each) =>
          each.item.id === item.id ? { ...each, quantity } : each,
        )
      : [...this.selectedItems, { item, quantity }];
  };

  removeItem = (itemId: string) => {
    this.selectedItems = this.selectedItems.filter(
      (each) => each.item.id !== itemId,
    );
  };

  updateItemQuantity = (itemId: string, quantity: number) => {
    this.selectedItems = this.selectedItems.map((each) =>
      each.item.id === itemId ? { ...each, quantity } : each,
    );
  };
}

declare module '@ember/service' {
  interface Registry {
    'global-sequential-mode': GlobalSequentialModeService;
  }
}
