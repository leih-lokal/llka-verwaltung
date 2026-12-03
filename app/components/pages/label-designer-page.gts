/**
 * Label Designer Page
 * Generate printable labels for items with QR codes
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import {
  isDestroyed,
  isDestroying,
  registerDestructor,
} from '@ember/destroyable';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import type RouterService from '@ember/routing/router-service';
import type Transition from '@ember/routing/transition';
import { type Registry as Services, service } from '@ember/service';
import { t } from 'ember-intl';
import { eq } from 'ember-truth-helpers';
import { ItemSelector } from '@/components/label-designer/item-selector';
import { LabelPreview } from '@/components/label-designer/label-preview';
import type { LabelType } from '@/components/label-designer/labels';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { RadioGroup, RadioGroupItem } from '@/components/ui/radio-group';
import { pb } from '@/lib/pocketbase/client';
import type ToastService from '@/services/toast';
import type { Item } from '@/types';
import Tag from '~icons/lucide/tag';

type SelectionMode = 'single' | 'multi';

/** Largest IID range fetched (and rendered as labels) at once */
const MAX_RANGE_SIZE = 500;

export class LabelDesignerPage extends Component {
  @service declare intl: Services['intl'];
  @service declare router: RouterService;
  @service declare toast: ToastService;

  @tracked mode: SelectionMode = 'single';
  @tracked selectedItem: Item | null = null;
  @tracked selectedItems: Item[] = [];
  @tracked selectedLabelType: LabelType = 'default';
  @tracked startId = '';
  @tracked endId = '';
  @tracked isLoadingRange = false;

  constructor(owner: Owner, args: object) {
    super(owner, args);
    // the route declares no query params; read ?itemId= from the route info
    const onRouteChange = (transition: Transition) => {
      if (transition.to?.name === 'label-designer')
        this.loadItemFromQuery(transition.to.queryParams);
    };
    this.loadItemFromQuery(this.router.currentRoute?.queryParams);
    this.router.on('routeDidChange', onRouteChange);
    registerDestructor(this, () =>
      this.router.off('routeDidChange', onRouteChange),
    );
  }

  get displayItems() {
    if (this.mode === 'single')
      return this.selectedItem ? [this.selectedItem] : [];
    return this.selectedItems;
  }

  loadItemFromQuery(params: Record<string, unknown> = {}) {
    const itemId = params['itemId'];
    if (typeof itemId === 'string' && itemId) void this.fetchItem(itemId);
  }

  async fetchItem(itemId: string) {
    try {
      const item = await pb.collection('item').getOne<Item>(itemId);
      if (isDestroying(this) || isDestroyed(this)) return;
      this.selectedItem = item;
      this.mode = 'single';
    } catch (error) {
      console.error('Error loading item:', error);
      this.toast.error(this.intl.t('label-designer.item-load-error'));
    }
  }

  changeMode = (value: string) => {
    this.mode = value as SelectionMode;
    this.selectedItem = null;
    this.selectedItems = [];
  };

  selectItem = (item: Item | null) => {
    this.selectedItem = item;
  };

  changeLabelType = (type: LabelType) => {
    this.selectedLabelType = type;
  };

  setStartId = (event: Event) => {
    this.startId = (event.target as HTMLInputElement).value;
  };

  setEndId = (event: Event) => {
    this.endId = (event.target as HTMLInputElement).value;
  };

  fetchRange = async () => {
    if (!this.startId || !this.endId) {
      this.toast.error(this.intl.t('label-designer.range.error.missing'));
      return;
    }

    const start = parseInt(this.startId, 10);
    const end = parseInt(this.endId, 10);

    if (isNaN(start) || isNaN(end)) {
      this.toast.error(this.intl.t('label-designer.range.error.invalid'));
      return;
    }

    if (start > end) {
      this.toast.error(this.intl.t('label-designer.range.error.order'));
      return;
    }

    if (end - start + 1 > MAX_RANGE_SIZE) {
      this.toast.error(
        this.intl.t('label-designer.range.error.too-large', {
          max: MAX_RANGE_SIZE,
        }),
      );
      return;
    }

    this.isLoadingRange = true;
    try {
      const items = await pb.collection('item').getFullList<Item>({
        filter: pb.filter(
          'iid >= {:start} && iid <= {:end} && status != "deleted"',
          { start, end },
        ),
        sort: 'iid',
      });
      if (isDestroying(this) || isDestroyed(this)) return;

      if (items.length === 0) {
        this.toast.error(this.intl.t('label-designer.range.error.empty'));
      } else {
        this.selectedItems = items;
        this.toast.success(
          this.intl.t('label-designer.range.found', { count: items.length }),
        );
      }
    } catch (error) {
      console.error('Error fetching items:', error);
      this.toast.error(this.intl.t('label-designer.range.error.load'));
    } finally {
      if (!isDestroying(this) && !isDestroyed(this))
        this.isLoadingRange = false;
    }
  };

  <template>
    <div class="space-y-6">
      <Card>
        <CardHeader>
          <CardTitle @class="flex items-center gap-2">
            <Tag class="h-5 w-5" />
            <span>{{t "label-designer.title"}}</span>
          </CardTitle>
        </CardHeader>
        <CardContent @class="space-y-6">
          <div class="space-y-3">
            <Label>{{t "label-designer.mode.label"}}</Label>
            <RadioGroup @value={{this.mode}} @onValueChange={{this.changeMode}}>
              <div class="flex items-center space-x-2">
                <RadioGroupItem @value="single" id="single" />
                <Label @for="single" @class="font-normal cursor-pointer">
                  {{t "label-designer.mode.single"}}
                </Label>
              </div>
              <div class="flex items-center space-x-2">
                <RadioGroupItem @value="multi" id="multi" />
                <Label @for="multi" @class="font-normal cursor-pointer">
                  {{t "label-designer.mode.multi"}}
                </Label>
              </div>
            </RadioGroup>
          </div>

          {{#if (eq this.mode "single")}}
            <ItemSelector
              @selectedItem={{this.selectedItem}}
              @onItemSelect={{this.selectItem}}
            />
          {{else}}
            <div class="space-y-3">
              <Label>{{t "label-designer.range.label"}}</Label>
              <div class="flex items-end gap-3">
                <div class="flex-1">
                  <Label @for="start-id" @class="text-sm text-muted-foreground">
                    {{t "label-designer.range.start"}}
                  </Label>
                  <Input
                    id="start-id"
                    @type="number"
                    placeholder={{t "label-designer.range.start-placeholder"}}
                    value={{this.startId}}
                    {{on "input" this.setStartId}}
                  />
                </div>
                <div class="flex-1">
                  <Label @for="end-id" @class="text-sm text-muted-foreground">
                    {{t "label-designer.range.end"}}
                  </Label>
                  <Input
                    id="end-id"
                    @type="number"
                    placeholder={{t "label-designer.range.end-placeholder"}}
                    value={{this.endId}}
                    {{on "input" this.setEndId}}
                  />
                </div>
                <Button
                  @disabled={{this.isLoadingRange}}
                  {{on "click" this.fetchRange}}
                >
                  {{#if this.isLoadingRange}}
                    {{t "label-designer.range.loading"}}
                  {{else}}
                    {{t "label-designer.range.load"}}
                  {{/if}}
                </Button>
              </div>
              {{#if this.selectedItems.length}}
                <p class="text-sm text-muted-foreground">
                  {{t
                    "label-designer.range.selected"
                    count=this.selectedItems.length
                  }}
                </p>
              {{/if}}
            </div>
          {{/if}}

          {{#if this.displayItems.length}}
            <LabelPreview
              @items={{this.displayItems}}
              @labelType={{this.selectedLabelType}}
              @onLabelTypeChange={{this.changeLabelType}}
            />
          {{/if}}
        </CardContent>
      </Card>
    </div>
  </template>
}
