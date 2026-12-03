/**
 * Settings/Configuration page with tabbed interface
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import { LinkTo } from '@ember/routing';
import { type Registry as Services, service } from '@ember/service';
import { t } from 'ember-intl';
import { not, or } from 'ember-truth-helpers';
import { AppearanceTab } from '@/components/settings/appearance-tab';
import { BrandingTab } from '@/components/settings/branding-tab';
import { FeaturesTab } from '@/components/settings/features-tab';
import { OpeningHoursTab } from '@/components/settings/opening-hours-tab';
import { Button } from '@/components/ui/button';
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import { pb } from '@/lib/pocketbase/client';
import { createSettingsCollection } from '@/lib/settings/collection-schema';
import type SettingsService from '@/services/settings';
import type ToastService from '@/services/toast';
import AlertTriangle from '~icons/lucide/triangle-alert';
import Clock from '~icons/lucide/clock';
import Loader2 from '~icons/lucide/loader-circle';
import Paintbrush from '~icons/lucide/paintbrush';
import Settings from '~icons/lucide/settings';
import Sparkles from '~icons/lucide/sparkles';
import ToggleLeft from '~icons/lucide/toggle-left';

const CONFIRMATION_TEXT = 'ERSTELLEN';

const ignore = () => {};

export class SettingsPage extends Component {
  @service declare intl: Services['intl'];
  @service declare settings: SettingsService;
  @service declare toast: ToastService;

  @tracked showMissingCollectionDialog: boolean;
  @tracked confirmationInput = '';
  @tracked isCreatingCollection = false;

  constructor(owner: Owner, args: object) {
    super(owner, args);
    this.showMissingCollectionDialog = !this.settings.collectionExists;
  }

  get isGone() {
    return isDestroying(this) || isDestroyed(this);
  }

  get isConfirmationValid() {
    return this.confirmationInput === CONFIRMATION_TEXT;
  }

  handleConfirmationInput = (e: Event) => {
    this.confirmationInput = (e.target as HTMLInputElement).value.toUpperCase();
  };

  handleReturn = () => window.history.back();

  handleCreateCollection = async () => {
    this.isCreatingCollection = true;
    const unknown = this.intl.t('settings.missing-collection.unknown-error');
    try {
      const result = await createSettingsCollection(
        pb.baseURL,
        pb.authStore.token,
      );
      if (!result.success) throw new Error(result.error || unknown);

      this.toast.success(this.intl.t('settings.missing-collection.success'));
      if (!this.isGone) {
        this.showMissingCollectionDialog = false;
        this.confirmationInput = '';
      }
      await this.settings.refreshSettings();
    } catch (error) {
      console.error('Failed to create settings collection:', error);
      const message = error instanceof Error ? error.message : unknown;
      this.toast.error(
        this.intl.t('settings.missing-collection.error', { message }),
      );
    } finally {
      if (!this.isGone) this.isCreatingCollection = false;
    }
  };

  <template>
    <Dialog @open={{this.showMissingCollectionDialog}} @onOpenChange={{ignore}}>
      <DialogContent @showCloseButton={{false}} @class="sm:max-w-md">
        <DialogHeader>
          <DialogTitle @class="flex items-center gap-2 text-amber-600">
            <AlertTriangle class="h-5 w-5" />
            {{t "settings.missing-collection.title"}}
          </DialogTitle>
          <DialogDescription @class="text-left space-y-3 pt-2">
            <p>
              {{t "settings.missing-collection.exists-before"}}
              <code
                class="bg-muted px-1 py-0.5 rounded text-sm"
              >settings</code>{{t "settings.missing-collection.exists-after"}}
            </p>
            <p>{{t "settings.missing-collection.create-hint"}}</p>
          </DialogDescription>
        </DialogHeader>

        <div class="space-y-3 py-4">
          <Label @for="confirmation" @class="text-sm text-muted-foreground">
            {{t "settings.missing-collection.type-before"}}
            <span
              class="font-mono font-bold text-foreground"
            >{{CONFIRMATION_TEXT}}</span>
            {{t "settings.missing-collection.type-after"}}
          </Label>
          <Input
            id="confirmation"
            value={{this.confirmationInput}}
            placeholder={{CONFIRMATION_TEXT}}
            autocomplete="off"
            disabled={{this.isCreatingCollection}}
            @class="font-mono"
            {{on "input" this.handleConfirmationInput}}
          />
        </div>

        <DialogFooter @class="flex-col-reverse sm:flex-row gap-2">
          <Button
            @variant="outline"
            @class="w-full sm:w-auto"
            @disabled={{this.isCreatingCollection}}
            {{on "click" this.handleReturn}}
          >
            {{t "settings.missing-collection.back"}}
          </Button>
          <Button
            @class="w-full sm:w-auto"
            @disabled={{or
              (not this.isConfirmationValid)
              this.isCreatingCollection
            }}
            {{on "click" this.handleCreateCollection}}
          >
            {{#if this.isCreatingCollection}}
              <Loader2 class="mr-2 h-4 w-4 animate-spin" />
              {{t "settings.missing-collection.creating"}}
            {{else}}
              {{t "settings.missing-collection.create"}}
            {{/if}}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>

    <div class="container max-w-4xl mx-auto px-4 py-8">
      <div class="space-y-6">
        <div class="flex items-center justify-between">
          <div>
            <h1 class="text-2xl font-bold flex items-center gap-2">
              <Settings class="h-6 w-6" />
              {{t "settings.title"}}
            </h1>
            <p class="text-muted-foreground mt-1">
              {{t "settings.description"}}
            </p>
          </div>
          <Button @asChild={{true}} @variant="outline" as |b|>
            <LinkTo @route="setup" class={{b.classes}}>
              <Sparkles class="h-4 w-4 mr-2" />
              {{if
                this.settings.setup_complete
                (t "settings.setup-restart")
                (t "settings.setup-start")
              }}
            </LinkTo>
          </Button>
        </div>

        <Tabs @defaultValue="branding" @class="space-y-6">
          <TabsList @class="grid w-full grid-cols-4">
            <TabsTrigger
              @value="branding"
              @class="flex items-center gap-2"
              aria-label={{t "settings.tab.branding"}}
            >
              <Settings class="h-4 w-4" />
              <span class="hidden sm:inline">{{t
                  "settings.tab.branding"
                }}</span>
            </TabsTrigger>
            <TabsTrigger
              @value="appearance"
              @class="flex items-center gap-2"
              aria-label={{t "settings.tab.appearance"}}
            >
              <Paintbrush class="h-4 w-4" />
              <span class="hidden sm:inline">{{t
                  "settings.tab.appearance"
                }}</span>
            </TabsTrigger>
            <TabsTrigger
              @value="features"
              @class="flex items-center gap-2"
              aria-label={{t "settings.tab.features"}}
            >
              <ToggleLeft class="h-4 w-4" />
              <span class="hidden sm:inline">{{t
                  "settings.tab.features"
                }}</span>
            </TabsTrigger>
            <TabsTrigger
              @value="opening-hours"
              @class="flex items-center gap-2"
              aria-label={{t "settings.tab.opening-hours"}}
            >
              <Clock class="h-4 w-4" />
              <span class="hidden sm:inline">{{t
                  "settings.tab.opening-hours"
                }}</span>
            </TabsTrigger>
          </TabsList>

          <TabsContent @value="branding">
            <BrandingTab />
          </TabsContent>
          <TabsContent @value="appearance">
            <AppearanceTab />
          </TabsContent>
          <TabsContent @value="features">
            <FeaturesTab />
          </TabsContent>
          <TabsContent @value="opening-hours">
            <OpeningHoursTab />
          </TabsContent>
        </Tabs>
      </div>
    </div>
  </template>
}
