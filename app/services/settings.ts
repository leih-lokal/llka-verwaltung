import Service from '@ember/service';
import { tracked } from '@glimmer/tracking';

/** Mock of the white-label settings (hooks/use-settings.tsx in the React app). */
export default class SettingsService extends Service {
  @tracked app_name = 'leih.lokal';
  @tracked tagline = 'Verwaltungssoftware';
  /** "shit" splits the ID into two boxes; any other value is a prefix. */
  @tracked id_format = 'shit';
  @tracked id_padding = 4;
  @tracked reservations_enabled = true;
  logoUrl = '/smile.svg';
}

declare module '@ember/service' {
  interface Registry {
    settings: SettingsService;
  }
}
