import EmberRouter from '@embroider/router';
import config from 'llka-ember/config/environment';

export default class Router extends EmberRouter {
  location = config.locationType;
  rootURL = config.rootURL;
}

Router.map(function () {
  this.route('dashboard');
  this.route('customers');
  this.route('items');
  this.route('rentals');
  this.route('reservations');
  this.route('bookings');
});
