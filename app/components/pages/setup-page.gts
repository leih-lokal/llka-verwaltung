/**
 * Setup Wizard Page
 * First-time configuration flow for white-label setup
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { concat } from '@ember/helper';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import type RouterService from '@ember/routing/router-service';
import { type Registry as Services, service } from '@ember/service';
import { htmlSafe } from '@ember/template';
import { t } from 'ember-intl';
import { eq, lt, not } from 'ember-truth-helpers';
import config from 'llka-verwaltung/config/environment';
import { readDataUrl } from '@/components/settings/branding-tab';
import { Button } from '@/components/ui/button';
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card';
import { ColorPicker } from '@/components/ui/color-picker';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { compressBrandingAsset } from '@/lib/image/compress';
import { pb } from '@/lib/pocketbase/client';
import { cn } from '@/lib/utils';
import { DEFAULT_SETTINGS } from '@/types';
import type SettingsService from '@/services/settings';
import type ToastService from '@/services/toast';
import ArrowLeft from '~icons/lucide/arrow-left';
import ArrowRight from '~icons/lucide/arrow-right';
import Building2 from '~icons/lucide/building-2';
import Check from '~icons/lucide/check';
import Palette from '~icons/lucide/palette';
import PartyPopper from '~icons/lucide/party-popper';
import Sparkles from '~icons/lucide/sparkles';
import Upload from '~icons/lucide/upload';
import X from '~icons/lucide/x';

const LOGO_MAX = 500;

const STEPS = [
  { id: 'welcome', icon: Sparkles },
  { id: 'branding', icon: Building2 },
  { id: 'appearance', icon: Palette },
  { id: 'complete', icon: PartyPopper },
] as const;

type StepId = (typeof STEPS)[number]['id'];

const LAST_INDEX = STEPS.length - 1;

const bg = (color: string) => htmlSafe(`background-color: ${color}`);
const outlineColor = (color: string) =>
  htmlSafe(`border-color: ${color}; color: ${color}`);

function stepCircleClass(index: number, current: number) {
  const isActive = index === current;
  const isCompleted = index < current;
  return cn(
    'w-10 h-10 rounded-full flex items-center justify-center border-2 transition-colors',
    isActive && 'border-primary bg-primary text-primary-foreground',
    isCompleted && 'border-primary bg-primary/20 text-primary',
    !isActive &&
      !isCompleted &&
      'border-muted-foreground/30 text-muted-foreground/50',
  );
}

function stepLabelClass(index: number, current: number) {
  return cn(
    'text-xs mt-1 font-medium',
    index === current ? 'text-primary' : 'text-muted-foreground',
  );
}

function stepLineClass(index: number, current: number) {
  return cn(
    'w-16 h-0.5 mx-2',
    index < current ? 'bg-primary' : 'bg-muted-foreground/30',
  );
}

function applyColor(color: string) {
  if (!color) return;
  const root = document.documentElement;
  root.style.setProperty('--primary', color);
  root.style.setProperty('--accent', color);
  root.style.setProperty('--ring', color);
}

const inputValue = (event: Event) => (event.target as HTMLInputElement).value;

export class SetupPage extends Component {
  @service declare intl: Services['intl'];
  @service declare router: RouterService;
  @service declare settings: SettingsService;
  @service declare toast: ToastService;

  @tracked currentStep: StepId = 'welcome';
  @tracked isSaving = false;
  @tracked appName: string;
  @tracked tagline: string;
  @tracked logoFile: File | null = null;
  @tracked logoPreview: string | null = null;
  @tracked primaryColor: string;

  logoInput: HTMLInputElement | null = null;
  smileUrl = `${config.rootURL}smile.svg`;

  constructor(owner: Owner, args: object) {
    super(owner, args);
    this.appName = this.settings.app_name;
    this.tagline = this.settings.tagline;
    this.primaryColor = this.settings.primary_color;
    applyColor(this.primaryColor);
  }

  get isGone() {
    return isDestroying(this) || isDestroyed(this);
  }

  get currentIndex() {
    return STEPS.findIndex((s) => s.id === this.currentStep);
  }

  get isFirstStep() {
    return this.currentIndex === 0;
  }

  get isLastStep() {
    return this.currentIndex === LAST_INDEX;
  }

  setAppName = (e: Event) => (this.appName = inputValue(e));
  setTagline = (e: Event) => (this.tagline = inputValue(e));

  setPrimaryColor = (color: string) => {
    this.primaryColor = color;
    applyColor(color);
  };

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

  pickLogo = () => document.getElementById('logo-upload')?.click();

  goNext = () => {
    if (!this.isLastStep) this.currentStep = STEPS[this.currentIndex + 1].id;
  };

  goBack = () => {
    if (!this.isFirstStep) this.currentStep = STEPS[this.currentIndex - 1].id;
  };

  skip = () => (this.currentStep = 'complete');

  handleComplete = async () => {
    this.isSaving = true;
    try {
      // plain object: the SDK sends multipart when it holds files
      const data: Record<string, unknown> = {
        app_name: this.appName,
        tagline: this.tagline,
        primary_color: this.primaryColor,
        setup_complete: true,
      };
      if (this.logoFile) {
        data.logo = await compressBrandingAsset(
          this.logoFile,
          this.settings.image_compression,
          LOGO_MAX,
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
      this.toast.success(this.intl.t('setup.success'));
      void this.router.transitionTo('dashboard');
    } catch (error) {
      console.error('Failed to save settings:', error);
      this.toast.error(this.intl.t('setup.error'));
    } finally {
      if (!this.isGone) this.isSaving = false;
    }
  };

  <template>
    <div class="min-h-screen flex flex-col items-center justify-center p-4">
      <div class="w-full max-w-2xl mb-8">
        <div class="flex items-center justify-between">
          {{#each STEPS as |step index|}}
            <div class="flex items-center">
              <div class="flex flex-col items-center">
                <div class={{stepCircleClass index this.currentIndex}}>
                  {{#if (lt index this.currentIndex)}}
                    <Check class="h-5 w-5" />
                  {{else}}
                    <step.icon class="h-5 w-5" />
                  {{/if}}
                </div>
                <span class={{stepLabelClass index this.currentIndex}}>
                  {{t (concat "setup.step." step.id)}}
                </span>
              </div>
              {{#if (lt index LAST_INDEX)}}
                <div class={{stepLineClass index this.currentIndex}}></div>
              {{/if}}
            </div>
          {{/each}}
        </div>
      </div>

      <Card @class="w-full max-w-2xl">
        {{#if (eq this.currentStep "welcome")}}
          <CardHeader @class="text-center">
            <div class="mx-auto mb-4">
              <img
                src={{this.smileUrl}}
                alt={{t "setup.welcome.logo-alt"}}
                width="80"
                height="80"
                class="h-20 w-20"
              />
            </div>
            <CardTitle @class="text-2xl">{{t "setup.welcome.title"}}</CardTitle>
            <CardDescription @class="text-base">
              {{t "setup.welcome.description"}}
            </CardDescription>
          </CardHeader>
          <CardContent @class="space-y-4">
            <div
              class="bg-muted/50 rounded-lg p-4 text-sm text-muted-foreground"
            >
              <p class="font-medium text-foreground mb-2">{{t
                  "setup.welcome.expect"
                }}</p>
              <ul class="list-disc list-inside space-y-1">
                <li>{{t "setup.welcome.expect-name"}}</li>
                <li>{{t "setup.welcome.expect-logo"}}</li>
                <li>{{t "setup.welcome.expect-color"}}</li>
              </ul>
            </div>
          </CardContent>
        {{/if}}

        {{#if (eq this.currentStep "branding")}}
          <CardHeader>
            <CardTitle>{{t "setup.step.branding"}}</CardTitle>
            <CardDescription>{{t
                "setup.branding.description"
              }}</CardDescription>
          </CardHeader>
          <CardContent @class="space-y-6">
            <div class="space-y-2">
              <Label @for="app-name">{{t "setup.branding.app-name"}}</Label>
              <Input
                id="app-name"
                value={{this.appName}}
                placeholder={{t "setup.branding.app-name-placeholder"}}
                {{on "input" this.setAppName}}
              />
              <p class="text-xs text-muted-foreground">
                {{t "setup.branding.app-name-hint"}}
              </p>
            </div>

            <div class="space-y-2">
              <Label @for="tagline">{{t "setup.branding.tagline"}}</Label>
              <Input
                id="tagline"
                value={{this.tagline}}
                placeholder={{t "setup.branding.tagline-placeholder"}}
                {{on "input" this.setTagline}}
              />
            </div>

            <div class="space-y-2">
              <Label>{{t "setup.branding.logo"}}</Label>
              <div class="flex items-start gap-4">
                <div
                  class="flex-shrink-0 w-20 h-20 border-2 border-dashed rounded-lg flex items-center justify-center bg-muted"
                >
                  {{#if this.logoPreview}}
                    <img
                      src={{this.logoPreview}}
                      alt={{t "setup.branding.logo-preview"}}
                      class="w-full h-full object-contain rounded-lg"
                    />
                  {{else}}
                    <Building2 class="w-8 h-8 text-muted-foreground" />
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
                      {{t "setup.branding.upload"}}
                    </Button>
                    {{#if this.logoPreview}}
                      <Button
                        @variant="ghost"
                        @size="icon"
                        aria-label={{t "settings.branding.logo-remove"}}
                        {{on "click" this.clearLogo}}
                      >
                        <X class="w-4 h-4" />
                      </Button>
                    {{/if}}
                  </div>
                  <p class="text-xs text-muted-foreground">
                    {{t "setup.branding.logo-hint"}}
                  </p>
                </div>
              </div>
            </div>
          </CardContent>
        {{/if}}

        {{#if (eq this.currentStep "appearance")}}
          <CardHeader>
            <CardTitle>{{t "setup.step.appearance"}}</CardTitle>
            <CardDescription>{{t
                "setup.appearance.description"
              }}</CardDescription>
          </CardHeader>
          <CardContent @class="space-y-6">
            <div class="space-y-4">
              <Label>{{t "setup.appearance.color"}}</Label>
              <ColorPicker
                @value={{this.primaryColor}}
                @onChange={{this.setPrimaryColor}}
              />
              <p class="text-xs text-muted-foreground">
                {{t "setup.appearance.color-hint"}}
              </p>
            </div>

            <div class="border rounded-lg p-4 space-y-3">
              <p class="text-sm font-medium">{{t
                  "setup.appearance.preview"
                }}</p>
              <div class="flex items-center gap-3">
                <Button @class="text-white" style={{bg this.primaryColor}}>
                  {{t "setup.appearance.primary-button"}}
                </Button>
                <Button
                  @variant="outline"
                  style={{outlineColor this.primaryColor}}
                >
                  {{t "setup.appearance.secondary-button"}}
                </Button>
              </div>
              <div
                class="h-2 rounded-full"
                style={{bg this.primaryColor}}
              ></div>
            </div>
          </CardContent>
        {{/if}}

        {{#if (eq this.currentStep "complete")}}
          <CardHeader @class="text-center">
            <div
              class="mx-auto mb-4 w-16 h-16 rounded-full bg-green-100 flex items-center justify-center"
            >
              <Check class="h-8 w-8 text-green-600" />
            </div>
            <CardTitle @class="text-2xl">{{t
                "setup.complete.title"
              }}</CardTitle>
            <CardDescription @class="text-base">
              {{t "setup.complete.description"}}
            </CardDescription>
          </CardHeader>
          <CardContent @class="space-y-4">
            <div class="bg-muted/50 rounded-lg p-4">
              <p class="font-medium mb-2">{{t "setup.complete.summary"}}</p>
              <dl class="space-y-1 text-sm">
                <div class="flex justify-between">
                  <dt class="text-muted-foreground">{{t
                      "setup.complete.name"
                    }}</dt>
                  <dd class="font-medium">{{if
                      this.appName
                      this.appName
                      "leih.lokal"
                    }}</dd>
                </div>
                {{#if this.tagline}}
                  <div class="flex justify-between">
                    <dt class="text-muted-foreground">{{t
                        "setup.complete.tagline"
                      }}</dt>
                    <dd class="font-medium">{{this.tagline}}</dd>
                  </div>
                {{/if}}
                <div class="flex justify-between items-center">
                  <dt class="text-muted-foreground">{{t
                      "setup.complete.color"
                    }}</dt>
                  <dd class="flex items-center gap-2">
                    <div
                      class="w-4 h-4 rounded-full border"
                      style={{bg this.primaryColor}}
                    ></div>
                  </dd>
                </div>
                <div class="flex justify-between items-center">
                  <dt class="text-muted-foreground">{{t
                      "setup.complete.logo"
                    }}</dt>
                  <dd>{{if
                      this.logoFile
                      (t "setup.complete.uploaded")
                      (t "setup.complete.default")
                    }}</dd>
                </div>
              </dl>
            </div>

            <p class="text-sm text-muted-foreground text-center">
              {{t "setup.complete.hint"}}
            </p>
          </CardContent>
        {{/if}}

        <div class="flex justify-between p-6 pt-0">
          <Button
            @variant="ghost"
            @disabled={{this.isFirstStep}}
            {{on "click" this.goBack}}
          >
            <ArrowLeft class="mr-2 h-4 w-4" />
            {{t "setup.back"}}
          </Button>

          {{#if this.isLastStep}}
            <Button
              @disabled={{this.isSaving}}
              {{on "click" this.handleComplete}}
            >
              {{if this.isSaving (t "setup.saving") (t "setup.finish")}}
            </Button>
          {{else}}
            <Button {{on "click" this.goNext}}>
              {{t "setup.next"}}
              <ArrowRight class="ml-2 h-4 w-4" />
            </Button>
          {{/if}}
        </div>
      </Card>

      {{#if (not this.isLastStep)}}
        <button
          type="button"
          class="mt-4 text-sm text-muted-foreground hover:text-foreground transition-colors"
          {{on "click" this.skip}}
        >
          {{t "setup.skip"}}
        </button>
      {{/if}}
    </div>
  </template>
}
