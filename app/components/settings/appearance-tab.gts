/**
 * Settings tab: primary colour and ID format with a live preview
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { concat } from '@ember/helper';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import { type Registry as Services, service } from '@ember/service';
import { t } from 'ember-intl';
import { Button } from '@/components/ui/button';
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card';
import { ColorPicker } from '@/components/ui/color-picker';
import { FormattedId } from '@/components/ui/formatted-id';
import { Label } from '@/components/ui/label';
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from '@/components/ui/select';
import type SettingsService from '@/services/settings';
import type ToastService from '@/services/toast';

const ID_FORMAT_OPTIONS = [
  { value: 'shit', key: 'shit' },
  { value: '#', key: 'hash' },
  { value: 'Nr. ', key: 'nr' },
  { value: 'ID-', key: 'id' },
  { value: 'LL-', key: 'll' },
  { value: 'none', key: 'none' },
];

const PADDING_OPTIONS = ['0', '3', '4', '5'];

// "none" in the select is the empty prefix in storage
const toSelectValue = (format: string) => (format === '' ? 'none' : format);
const toStorageValue = (format: string) => (format === 'none' ? '' : format);

export class AppearanceTab extends Component {
  @service declare intl: Services['intl'];
  @service declare settings: SettingsService;
  @service declare toast: ToastService;

  @tracked primaryColor: string;
  @tracked idFormat: string;
  @tracked idPadding: number;
  @tracked isSaving = false;

  constructor(owner: Owner, args: object) {
    super(owner, args);
    this.primaryColor = this.settings.primary_color;
    this.idFormat = toSelectValue(this.settings.id_format);
    this.idPadding = this.settings.id_padding;
  }

  get isShitFormat() {
    return this.idFormat === 'shit';
  }

  get effectivePadding() {
    return this.isShitFormat ? 4 : this.idPadding;
  }

  get storageFormat() {
    return toStorageValue(this.idFormat);
  }

  get formatLabel() {
    const option = ID_FORMAT_OPTIONS.find((o) => o.value === this.idFormat);
    return option
      ? this.intl.t(`settings.appearance.format-option.${option.key}`)
      : this.idFormat;
  }

  get paddingValue() {
    return String(this.idPadding);
  }

  get paddingLabel() {
    const key = String(this.idPadding);
    return PADDING_OPTIONS.includes(key)
      ? this.intl.t(`settings.appearance.padding-option.${key}`)
      : key;
  }

  setPrimaryColor = (v: string) => (this.primaryColor = v);
  setIdFormat = (v: string) => (this.idFormat = v);
  setIdPadding = (v: string) => (this.idPadding = Number(v));

  handleSave = async () => {
    this.isSaving = true;
    try {
      const success = await this.settings.updateSettings({
        primary_color: this.primaryColor,
        id_format: this.storageFormat,
        id_padding: this.effectivePadding,
      });
      if (success) {
        this.toast.success(this.intl.t('settings.appearance.saved'));
      }
    } catch (error) {
      console.error('Failed to save appearance settings:', error);
      this.toast.error(this.intl.t('settings.save-error'));
    } finally {
      if (!isDestroying(this) && !isDestroyed(this)) this.isSaving = false;
    }
  };

  <template>
    <div class="space-y-6">
      <Card>
        <CardHeader>
          <CardTitle>{{t "settings.appearance.color-title"}}</CardTitle>
          <CardDescription>
            {{t "settings.appearance.color-description"}}
          </CardDescription>
        </CardHeader>
        <CardContent>
          <ColorPicker
            @value={{this.primaryColor}}
            @onChange={{this.setPrimaryColor}}
          />
          <p class="text-xs text-muted-foreground mt-3">
            {{t "settings.appearance.color-hint"}}
          </p>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle>{{t "settings.appearance.id-title"}}</CardTitle>
          <CardDescription>
            {{t "settings.appearance.id-description"}}
          </CardDescription>
        </CardHeader>
        <CardContent @class="space-y-4">
          <div class="grid gap-4 sm:grid-cols-2">
            <div class="space-y-2">
              <Label @for="id-format">{{t "settings.appearance.format"}}</Label>
              <Select
                @value={{this.idFormat}}
                @onValueChange={{this.setIdFormat}}
              >
                <SelectTrigger id="id-format">
                  <SelectValue>{{this.formatLabel}}</SelectValue>
                </SelectTrigger>
                <SelectContent>
                  {{#each ID_FORMAT_OPTIONS as |option|}}
                    <SelectItem @value={{option.value}}>
                      {{t
                        (concat "settings.appearance.format-option." option.key)
                      }}
                    </SelectItem>
                  {{/each}}
                </SelectContent>
              </Select>
            </div>

            <div class="space-y-2">
              <Label @for="id-padding">{{t
                  "settings.appearance.padding"
                }}</Label>
              <Select
                @value={{this.paddingValue}}
                @onValueChange={{this.setIdPadding}}
                @disabled={{this.isShitFormat}}
              >
                <SelectTrigger id="id-padding">
                  <SelectValue>{{this.paddingLabel}}</SelectValue>
                </SelectTrigger>
                <SelectContent>
                  {{#each PADDING_OPTIONS as |option|}}
                    <SelectItem @value={{option}}>
                      {{t
                        (concat "settings.appearance.padding-option." option)
                      }}
                    </SelectItem>
                  {{/each}}
                </SelectContent>
              </Select>
              {{#if this.isShitFormat}}
                <p class="text-xs text-muted-foreground">
                  {{t "settings.appearance.shit-padding"}}
                </p>
              {{/if}}
            </div>
          </div>

          <div class="pt-4 border-t">
            <Label @class="text-muted-foreground">{{t
                "settings.appearance.preview"
              }}</Label>
            <div class="mt-2 flex items-center gap-4">
              <div class="px-3 py-2 bg-muted">
                <FormattedId
                  @id={{42}}
                  @formatOverride={{this.storageFormat}}
                  @paddingOverride={{this.effectivePadding}}
                  @size="lg"
                />
              </div>
              <span class="text-sm text-muted-foreground">
                {{t "settings.appearance.preview-example"}}
              </span>
            </div>
          </div>
        </CardContent>
      </Card>

      <div class="flex justify-end">
        <Button @disabled={{this.isSaving}} {{on "click" this.handleSave}}>
          {{if this.isSaving (t "settings.saving") (t "settings.save")}}
        </Button>
      </div>
    </div>
  </template>
}
