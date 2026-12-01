import Service, { service } from '@ember/service';
import { tracked } from '@glimmer/tracking';

import {
  areSingleKeyShortcutsEnabled,
  setSingleKeyShortcutsEnabled,
} from '@/lib/keyboard-shortcuts/preferences';

import type RouterService from '@ember/routing/router-service';

/**
 * Shared state of the keyboard shortcuts that `ui` does not hold: the
 * identity popover (G → W), the single-key preference and navigation.
 */
export default class GlobalShortcutsService extends Service {
  @service declare router: RouterService;

  @tracked identityPickerOpen = false;
  @tracked singleKeyEnabled = areSingleKeyShortcutsEnabled();

  setIdentityPickerOpen = (open: boolean) => {
    this.identityPickerOpen = open;
  };

  setSingleKeyEnabled = (enabled: boolean) => {
    setSingleKeyShortcutsEnabled(enabled);
    this.singleKeyEnabled = enabled;
  };

  /** Goes to `path` if the Ember router has a route for it; returns whether it did. */
  push = (path: string): boolean => {
    try {
      const route = this.router.recognize(path);
      if (!route || route.name === 'index') return false;
    } catch {
      return false;
    }
    void this.router.transitionTo(path);
    return true;
  };
}

declare module '@ember/service' {
  interface Registry {
    'global-shortcuts': GlobalShortcutsService;
  }
}
