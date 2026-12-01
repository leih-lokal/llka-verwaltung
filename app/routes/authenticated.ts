import Route from '@ember/routing/route';
import { service } from '@ember/service';
import type RouterService from '@ember/routing/router-service';
import type AuthService from '@/services/auth';
import type SettingsService from '@/services/settings';

/** Parent of every page behind the login. */
export default class AuthenticatedRoute extends Route {
  @service declare auth: AuthService;
  @service declare router: RouterService;
  @service declare settings: SettingsService;

  beforeModel() {
    if (!this.auth.isAuthenticated) {
      this.router.replaceWith('login');
      return;
    }
    // not awaited: the template shows the loading state meanwhile
    void this.settings.load().then(this.checkSetup);
  }

  // without the collection there is no redirect (older installations)
  private checkSetup = () => {
    const { isLoading, collectionExists, setup_complete } = this.settings;
    if (isLoading || this.router.currentURL?.startsWith('/setup')) return;
    if (collectionExists && !setup_complete) {
      // TODO: this.router.replaceWith('/setup') once the setup page is ported
      console.log('[Setup] setup is not complete; /setup is not ported yet');
    }
  };
}
