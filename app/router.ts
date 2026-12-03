import EmberRouter from '@embroider/router';
import config from 'llka-verwaltung/config/environment';

export default class Router extends EmberRouter {
  location = config.locationType;
  rootURL = config.rootURL;
}

Router.map(function () {
  this.route('login');
  // resetNamespace keeps the page route names short: `dashboard`, not
  // `authenticated.dashboard`
  this.route('authenticated', { path: '/' }, function () {
    this.route('dashboard', { resetNamespace: true });
    this.route('customers', { resetNamespace: true });
    this.route('items', { resetNamespace: true });
    this.route('rentals', { resetNamespace: true });
    this.route('reservations', { resetNamespace: true });
    this.route('bookings', { resetNamespace: true });
    this.route('overdue', { resetNamespace: true });
    this.route('system-check', { resetNamespace: true });
    this.route('logs', { resetNamespace: true });
    this.route('settings', { resetNamespace: true });
    this.route('setup', { resetNamespace: true });
    this.route('label-designer', { resetNamespace: true });
    this.route('items-analytics', {
      path: '/items/analytics',
      resetNamespace: true,
    });
  });
});
