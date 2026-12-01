import Route from '@ember/routing/route';
import { service } from '@ember/service';
import type RouterService from '@ember/routing/router-service';
import type AuthService from '@/services/auth';

export default class LoginRoute extends Route {
  @service declare auth: AuthService;
  @service declare router: RouterService;

  beforeModel() {
    if (this.auth.isAuthenticated) this.router.replaceWith('dashboard');
  }
}
