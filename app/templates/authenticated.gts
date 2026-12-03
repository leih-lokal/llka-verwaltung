import Component from '@glimmer/component';
import type RouterService from '@ember/routing/router-service';
import type Owner from '@ember/owner';
import { service } from '@ember/service';
import KeyboardShortcutsProvider from '@/components/keyboard-shortcuts/keyboard-shortcuts-provider';
import KeyboardShortcutsReference from '@/components/keyboard-shortcuts/keyboard-shortcuts-reference';
import IdentityPicker from '@/components/layout/identity-picker';
import Navbar from '@/components/layout/navbar';
import OnPremisesNotification from '@/components/notifications/on-premises-notification';
import GlobalCommandMenu from '@/components/search/global-command-menu';
import QuickFindModal from '@/components/search/quick-find-modal';
import SequentialModeModal from '@/components/sequential-mode/sequential-mode-modal';
import RealtimeStatus from '@/components/ui/realtime-status';
import type SettingsService from '@/services/settings';

// redirects whenever the condition turns true, as the React guard's effect
class RedirectToSetup extends Component {
  @service declare router: RouterService;

  constructor(owner: Owner, args: object) {
    super(owner, args);
    void Promise.resolve().then(() => this.router.replaceWith('setup'));
  }
}

/** Layout of every page behind the login (app/(dashboard)/layout.tsx). */
export default class Authenticated extends Component {
  @service declare router: RouterService;
  @service declare settings: SettingsService;

  // the setup wizard has no navbar (app/(dashboard)/setup/layout.tsx)
  get isSetupPage() {
    return this.router.currentRouteName === 'setup';
  }

  get isLoadingSettings() {
    // the wizard stays mounted while it refreshes the settings on finish
    return this.isSetupPage ? !this.settings.isLoaded : this.settings.isLoading;
  }

  // without the collection there is no redirect (older installations)
  get awaitsSetup() {
    return (
      !this.isSetupPage &&
      this.settings.collectionExists &&
      !this.settings.setup_complete
    );
  }

  <template>
    {{#if this.isLoadingSettings}}
      <div class="flex h-screen items-center justify-center">
        <div class="text-center">
          <div
            class="h-8 w-8 animate-spin border-4 border-primary border-t-transparent mx-auto"
          ></div>
          <p class="mt-4 text-sm text-muted-foreground">Lädt Einstellungen...</p>
        </div>
      </div>
    {{else if this.isSetupPage}}
      <div class="min-h-screen bg-background">
        {{outlet}}
      </div>
    {{else if this.awaitsSetup}}
      <RedirectToSetup />
    {{else}}
      <div class="flex h-screen flex-col antialiased">
        <Navbar><IdentityPicker /></Navbar>
        <main class="flex-1 overflow-y-auto pt-16">
          {{outlet}}
        </main>
        <GlobalCommandMenu />
        <QuickFindModal />
        <SequentialModeModal />
        <RealtimeStatus />
        <OnPremisesNotification />
        <KeyboardShortcutsReference />
        <KeyboardShortcutsProvider />
      </div>
    {{/if}}
  </template>
}
