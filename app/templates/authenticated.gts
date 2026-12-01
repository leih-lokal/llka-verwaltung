import Component from '@glimmer/component';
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

/** Layout of every page behind the login (app/(dashboard)/layout.tsx). */
export default class Authenticated extends Component {
  @service declare settings: SettingsService;

  <template>
    {{#if this.settings.isLoading}}
      <div class="flex h-screen items-center justify-center">
        <div class="text-center">
          <div
            class="h-8 w-8 animate-spin border-4 border-primary border-t-transparent mx-auto"
          ></div>
          <p class="mt-4 text-sm text-muted-foreground">Lädt Einstellungen...</p>
        </div>
      </div>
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
