/**
 * Settings tab: app name, logo, favicon, footer
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import { type Registry as Services, service } from '@ember/service';
import { t } from 'ember-intl';
import { or } from 'ember-truth-helpers';
import { Button } from '@/components/ui/button';
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Switch } from '@/components/ui/switch';
import { compressBrandingAsset } from '@/lib/image/compress';
import { pb } from '@/lib/pocketbase/client';
import { DEFAULT_SETTINGS } from '@/types';
import type SettingsService from '@/services/settings';
import type ToastService from '@/services/toast';
import ImageIcon from '~icons/lucide/image';
import Upload from '~icons/lucide/upload';
import X from '~icons/lucide/x';

const LOGO_MAX = 500;
const FAVICON_MAX = 64;

export function readDataUrl(file: File): Promise<string> {
  return new Promise((resolve) => {
    const reader = new FileReader();
    reader.onloadend = () => resolve(reader.result as string);
    reader.readAsDataURL(file);
  });
}

const inputValue = (event: Event) => (event.target as HTMLInputElement).value;

export class BrandingTab extends Component {
  @service declare intl: Services['intl'];
  @service declare settings: SettingsService;
  @service declare toast: ToastService;

  @tracked appName: string;
  @tracked tagline: string;
  @tracked copyrightHolder: string;
  @tracked showPoweredBy: boolean;
  @tracked isSaving = false;
  @tracked logoFile: File | null = null;
  @tracked logoPreview: string | null = null;
  @tracked faviconFile: File | null = null;
  @tracked faviconPreview: string | null = null;

  logoInput: HTMLInputElement | null = null;
  faviconInput: HTMLInputElement | null = null;

  constructor(owner: Owner, args: object) {
    super(owner, args);
    const s = this.settings.settings;
    this.appName = s.app_name;
    this.tagline = s.tagline;
    this.copyrightHolder = s.copyright_holder;
    this.showPoweredBy = s.show_powered_by;
  }

  get isGone() {
    return isDestroying(this) || isDestroyed(this);
  }

  get currentLogoUrl() {
    return this.settings.getFileUrl(this.settings.logo);
  }

  get currentFaviconUrl() {
    return this.settings.getFileUrl(this.settings.favicon);
  }

  get copyrightPreview() {
    return this.intl.t('settings.branding.copyright-preview', {
      year: String(new Date().getFullYear()),
      holder:
        this.copyrightHolder ||
        this.intl.t('settings.branding.copyright-fallback'),
    });
  }

  setAppName = (e: Event) => (this.appName = inputValue(e));
  setTagline = (e: Event) => (this.tagline = inputValue(e));
  setCopyrightHolder = (e: Event) => (this.copyrightHolder = inputValue(e));
  setShowPoweredBy = (v: boolean) => (this.showPoweredBy = v);

  handleLogoChange = async (e: Event) => {
    const input = e.target as HTMLInputElement;
    this.logoInput = input;
    const file = input.files?.[0];
    if (!file) return;
    this.logoFile = file;
    const url = await readDataUrl(file);
    if (!this.isGone) this.logoPreview = url;
  };

  clearLogo = () => {
    this.logoFile = null;
    this.logoPreview = null;
    if (this.logoInput) this.logoInput.value = '';
  };

  handleFaviconChange = async (e: Event) => {
    const input = e.target as HTMLInputElement;
    this.faviconInput = input;
    const file = input.files?.[0];
    if (!file) return;
    this.faviconFile = file;
    const url = await readDataUrl(file);
    if (!this.isGone) this.faviconPreview = url;
  };

  clearFavicon = () => {
    this.faviconFile = null;
    this.faviconPreview = null;
    if (this.faviconInput) this.faviconInput.value = '';
  };

  pickLogo = () => document.getElementById('logo-upload')?.click();
  pickFavicon = () => document.getElementById('favicon-upload')?.click();

  handleSave = async () => {
    this.isSaving = true;
    try {
      // plain object: the SDK sends multipart when it holds files
      const data: Record<string, unknown> = {
        app_name: this.appName,
        tagline: this.tagline,
        copyright_holder: this.copyrightHolder,
        show_powered_by: this.showPoweredBy,
      };
      const compression = this.settings.image_compression;
      if (this.logoFile) {
        data.logo = await compressBrandingAsset(
          this.logoFile,
          compression,
          LOGO_MAX,
        );
      }
      if (this.faviconFile) {
        data.favicon = await compressBrandingAsset(
          this.faviconFile,
          compression,
          FAVICON_MAX,
        );
      }

      const raw = this.settings.rawSettings;
      if (raw) {
        await pb.collection('settings').update(raw.id, data);
      } else {
        await pb
          .collection('settings')
          .create({ ...DEFAULT_SETTINGS, ...data });
      }

      await this.settings.refreshSettings();
      // the refresh remounts the page (loading state), as in React
      if (!this.isGone) {
        this.clearLogo();
        this.clearFavicon();
      }
      this.toast.success(this.intl.t('settings.branding.saved'));
    } catch (error) {
      console.error('Failed to save branding settings:', error);
      this.toast.error(this.intl.t('settings.save-error'));
    } finally {
      if (!this.isGone) this.isSaving = false;
    }
  };

  <template>
    <div class="space-y-6">
      <Card>
        <CardHeader>
          <CardTitle>{{t "settings.branding.name-title"}}</CardTitle>
          <CardDescription>
            {{t "settings.branding.name-description"}}
          </CardDescription>
        </CardHeader>
        <CardContent @class="space-y-4">
          <div class="space-y-2">
            <Label @for="app-name">{{t "settings.branding.name"}}</Label>
            <Input
              id="app-name"
              value={{this.appName}}
              placeholder={{t "settings.branding.name-placeholder"}}
              {{on "input" this.setAppName}}
            />
          </div>
          <div class="space-y-2">
            <Label @for="tagline">{{t "settings.branding.tagline"}}</Label>
            <Input
              id="tagline"
              value={{this.tagline}}
              placeholder={{t "settings.branding.tagline-placeholder"}}
              {{on "input" this.setTagline}}
            />
          </div>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle>{{t "settings.branding.logo-title"}}</CardTitle>
          <CardDescription>
            {{t "settings.branding.logo-description"}}
          </CardDescription>
        </CardHeader>
        <CardContent @class="space-y-4">
          <div class="flex items-start gap-4">
            <div
              class="flex-shrink-0 w-20 h-20 border-2 border-dashed flex items-center justify-center bg-muted"
            >
              {{#if this.logoPreview}}
                <img
                  src={{this.logoPreview}}
                  alt={{t "settings.branding.logo-new"}}
                  class="w-full h-full object-contain"
                />
              {{else if this.currentLogoUrl}}
                <img
                  src={{this.currentLogoUrl}}
                  alt={{t "settings.branding.logo-current"}}
                  class="w-full h-full object-contain"
                />
              {{else}}
                <ImageIcon class="w-8 h-8 text-muted-foreground" />
              {{/if}}
            </div>

            <div class="flex-1 space-y-2">
              <input
                type="file"
                accept="image/png,image/svg+xml,image/jpeg"
                class="hidden"
                id="logo-upload"
                {{on "change" this.handleLogoChange}}
              />
              <div class="flex gap-2">
                <Button @variant="outline" {{on "click" this.pickLogo}}>
                  <Upload class="w-4 h-4 mr-2" />
                  {{t "settings.branding.logo-upload"}}
                </Button>
                {{#if (or this.logoPreview this.currentLogoUrl)}}
                  <Button
                    @variant="ghost"
                    @size="icon"
                    title={{t "settings.branding.logo-remove"}}
                    aria-label={{t "settings.branding.logo-remove"}}
                    {{on "click" this.clearLogo}}
                  >
                    <X class="w-4 h-4" />
                  </Button>
                {{/if}}
              </div>
              {{#if this.logoFile}}
                <p class="text-sm text-muted-foreground">
                  {{t "settings.branding.selected" name=this.logoFile.name}}
                </p>
              {{/if}}
            </div>
          </div>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle>{{t "settings.branding.favicon-title"}}</CardTitle>
          <CardDescription>
            {{t "settings.branding.favicon-description"}}
          </CardDescription>
        </CardHeader>
        <CardContent @class="space-y-4">
          <div class="flex items-start gap-4">
            <div
              class="flex-shrink-0 w-16 h-16 border-2 border-dashed flex items-center justify-center bg-muted"
            >
              {{#if this.faviconPreview}}
                <img
                  src={{this.faviconPreview}}
                  alt={{t "settings.branding.favicon-new"}}
                  class="w-full h-full object-contain"
                />
              {{else if this.currentFaviconUrl}}
                <img
                  src={{this.currentFaviconUrl}}
                  alt={{t "settings.branding.favicon-current"}}
                  class="w-full h-full object-contain"
                />
              {{else}}
                <ImageIcon class="w-6 h-6 text-muted-foreground" />
              {{/if}}
            </div>

            <div class="flex-1 space-y-2">
              <input
                type="file"
                accept="image/png,image/svg+xml,image/x-icon,image/vnd.microsoft.icon"
                class="hidden"
                id="favicon-upload"
                {{on "change" this.handleFaviconChange}}
              />
              <div class="flex gap-2">
                <Button @variant="outline" {{on "click" this.pickFavicon}}>
                  <Upload class="w-4 h-4 mr-2" />
                  {{t "settings.branding.favicon-upload"}}
                </Button>
                {{#if (or this.faviconPreview this.currentFaviconUrl)}}
                  <Button
                    @variant="ghost"
                    @size="icon"
                    title={{t "settings.branding.favicon-remove"}}
                    aria-label={{t "settings.branding.favicon-remove"}}
                    {{on "click" this.clearFavicon}}
                  >
                    <X class="w-4 h-4" />
                  </Button>
                {{/if}}
              </div>
              {{#if this.faviconFile}}
                <p class="text-sm text-muted-foreground">
                  {{t "settings.branding.selected" name=this.faviconFile.name}}
                </p>
              {{/if}}
            </div>
          </div>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle>{{t "settings.branding.footer-title"}}</CardTitle>
          <CardDescription>
            {{t "settings.branding.footer-description"}}
          </CardDescription>
        </CardHeader>
        <CardContent @class="space-y-4">
          <div class="space-y-2">
            <Label @for="copyright">{{t "settings.branding.copyright"}}</Label>
            <Input
              id="copyright"
              value={{this.copyrightHolder}}
              placeholder={{t "settings.branding.copyright-placeholder"}}
              {{on "input" this.setCopyrightHolder}}
            />
            <p class="text-xs text-muted-foreground">
              {{this.copyrightPreview}}
            </p>
          </div>

          <div class="flex items-center justify-between pt-2">
            <div class="space-y-0.5">
              <Label @for="powered-by">{{t
                  "settings.branding.powered-by"
                }}</Label>
              <p class="text-xs text-muted-foreground">
                {{t "settings.branding.powered-by-description"}}
              </p>
            </div>
            <Switch
              id="powered-by"
              @checked={{this.showPoweredBy}}
              @onCheckedChange={{this.setShowPoweredBy}}
            />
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
