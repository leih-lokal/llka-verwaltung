import Service, { service } from '@ember/service';
import { tracked } from '@glimmer/tracking';
import type RouterService from '@ember/routing/router-service';
import {
  getCurrentUser,
  isAuthenticated,
  login,
  logout,
  setupAutoRefresh,
} from '@/lib/pocketbase/auth';
import { pb } from '@/lib/pocketbase/client';

/** Login state of the PocketBase superuser (hooks/use-auth.ts in the React app). */
export default class AuthService extends Service {
  @service declare router: RouterService;

  @tracked isAuthenticated = isAuthenticated();
  @tracked user = getCurrentUser();

  private stopAutoRefresh = setupAutoRefresh();
  // a 401 clears the auth store (lib/pocketbase/client.ts); leave the app then
  private stopListening = pb.authStore.onChange(() => {
    const was = this.isAuthenticated;
    this.isAuthenticated = isAuthenticated();
    this.user = getCurrentUser();
    if (was && !this.isAuthenticated) this.router.transitionTo('login');
  });

  login = async (username: string, password: string, serverUrl?: string) => {
    const result = await login(username, password, serverUrl);
    this.isAuthenticated = isAuthenticated();
    this.user = getCurrentUser();
    return result;
  };

  logout = () => {
    logout();
    this.isAuthenticated = false;
    this.user = null;
    this.router.transitionTo('login');
  };

  willDestroy() {
    super.willDestroy();
    this.stopAutoRefresh();
    this.stopListening();
  }
}

declare module '@ember/service' {
  interface Registry {
    auth: AuthService;
  }
}
