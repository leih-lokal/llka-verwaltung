/**
 * Query parameters of a list page: `?open=<id>` (command menu, quick find;
 * `?view=<id>` in the React app) opens a record, `?action=new` the create
 * sheet. The routes declare no query params, so Ember keeps them out of the
 * URL; they are read from the router's route info.
 */

import { registerDestructor } from '@ember/destroyable';
import type RouterService from '@ember/routing/router-service';
import type Transition from '@ember/routing/transition';

export interface ListQueryParamHandlers {
  /** Open the record with this id */
  onOpen: (id: string) => void;
  /** Open the create sheet */
  onNew: () => void;
}

/**
 * Calls the handlers for the current route's query params and again on every
 * later transition to `routeName`, until `parent` is destroyed. Call it in
 * the page component's constructor.
 */
export function watchListQueryParams(
  parent: object,
  router: RouterService,
  routeName: string,
  handlers: ListQueryParamHandlers,
) {
  const apply = (params: Record<string, unknown> = {}) => {
    const id = params['open'] ?? params['view'];
    if (params['action'] === 'new') {
      handlers.onNew();
    } else if (typeof id === 'string') {
      handlers.onOpen(id);
    }
  };

  // A transition to the route while the page is shown creates no new page
  const onRouteChange = (transition: Transition) => {
    if (transition.to?.name === routeName) apply(transition.to.queryParams);
  };

  apply(router.currentRoute?.queryParams);
  router.on('routeDidChange', onRouteChange);
  registerDestructor(parent, () => router.off('routeDidChange', onRouteChange));
}
