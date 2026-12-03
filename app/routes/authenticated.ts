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
    // not awaited: the template shows the loading state meanwhile and
    // redirects to /setup when setup is not complete
    void this.settings.load();
  }
}
