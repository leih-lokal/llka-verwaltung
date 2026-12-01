import Service from '@ember/service';
import { tracked } from '@glimmer/tracking';

/**
 * Open state of the app-wide dialogs and the staff identity. Stands in for the
 * React context providers of app/(dashboard)/layout.tsx.
 */
export default class UiService extends Service {
  @tracked commandMenuOpen = false;
  @tracked quickFindOpen = false;
  @tracked sequentialModeOpen = false;
  @tracked shortcutsOpen = false;
  /** Staff initials written into new rentals (hooks/use-identity.tsx). */
  @tracked currentIdentity: string | null = null;
  @tracked recentIdentities: string[] = [];

  setIdentity = (identity: string | null) => {
    this.currentIdentity = identity;
    if (identity)
      this.recentIdentities = [
        identity,
        ...this.recentIdentities.filter((each) => each !== identity),
      ].slice(0, 5);
  };
}

declare module '@ember/service' {
  interface Registry {
    ui: UiService;
  }
}
