import Service, { service } from '@ember/service';
import { cached, tracked } from '@glimmer/tracking';
import config from 'llka-verwaltung/config/environment';
import { collections, pb } from '@/lib/pocketbase/client';
import {
  settingsFromRecord,
  type AppSettings,
} from '@/lib/utils/settings-record';
import { DEFAULT_SETTINGS, type Settings } from '@/types';
import type ToastService from '@/services/toast';

function applyPrimaryColor(color: string) {
  const root = document.documentElement;
  // --destructive stays red for delete actions
  for (const property of [
    '--primary',
    '--accent',
    '--ring',
    '--border',
    '--chart-1',
    '--sidebar-primary',
    '--sidebar-border',
    '--sidebar-ring',
  ])
    root.style.setProperty(property, color);
}

function updateFavicon(faviconUrl: string | null) {
  let link = document.querySelector<HTMLLinkElement>('link[rel="icon"]');
  if (!link) {
    link = document.createElement('link');
    link.rel = 'icon';
    document.head.appendChild(link);
  }
  link.href = faviconUrl || `${config.rootURL}favicon.svg`;
}

/**
 * White-label settings from the PocketBase `settings` collection, merged with
 * the defaults (hooks/use-settings.tsx in the React app). `load` runs when the
 * `authenticated` route is entered, `loadPublic` on the login page.
 */
export default class SettingsService extends Service {
  @service declare toast: ToastService;

  /** Settings record from PocketBase (null if none exists) */
  @tracked rawSettings: Settings | null = null;
  @tracked isLoading = true;
  /** Whether settings have been loaded at least once */
  @tracked isLoaded = false;
  /** Whether the settings collection exists in PocketBase */
  @tracked collectionExists = true;

  /** Login page: settings of the remembered server, readable without login */
  @tracked publicSettings: AppSettings = DEFAULT_SETTINGS;
  /** Login page: logo URL on the remembered server, null without a logo */
  @tracked publicLogoUrl: string | null = null;

  private loadId = 0;

  /** Current settings (merged with defaults) */
  @cached
  get settings(): AppSettings {
    return settingsFromRecord(this.rawSettings);
  }

  get app_name() {
    return this.settings.app_name;
  }
  get tagline() {
    return this.settings.tagline;
  }
  get logo() {
    return this.settings.logo;
  }
  get favicon() {
    return this.settings.favicon;
  }
  get copyright_holder() {
    return this.settings.copyright_holder;
  }
  get show_powered_by() {
    return this.settings.show_powered_by;
  }
  get primary_color() {
    return this.settings.primary_color;
  }
  /** "shit" splits the ID into two boxes; any other value is a prefix. */
  get id_format() {
    return this.settings.id_format;
  }
  get id_padding() {
    return this.settings.id_padding;
  }
  get reservations_enabled() {
    return this.settings.reservations_enabled;
  }
  get setup_complete() {
    return this.settings.setup_complete;
  }
  /** [day, open, close] triples */
  get opening_hours() {
    return this.settings.opening_hours;
  }
  get image_compression() {
    return this.settings.image_compression;
  }

  /** Uploaded logo, else the bundled one */
  get logoUrl(): string {
    return this.getFileUrl(this.settings.logo) ?? `${config.rootURL}smile.svg`;
  }

  /** Full URL of a settings file (logo, favicon) */
  getFileUrl = (filename: string | undefined): string | null => {
    if (!filename || !this.rawSettings) return null;
    return pb.files.getURL(this.rawSettings, filename);
  };

  load = async () => {
    const id = ++this.loadId;
    this.isLoading = true;
    let record: Settings | null = null;
    let collectionExists = true;
    try {
      const result = await collections.settings().getList<Settings>(1, 1);
      record = result.items[0] ?? null;
    } catch (error: unknown) {
      const pbError = error as { status?: number; message?: string };
      const message = pbError.message?.toLowerCase();
      const isCollectionNotFound =
        pbError.status === 404 ||
        message?.includes('not found') ||
        message?.includes('collection');

      if (isCollectionNotFound) {
        console.warn('Settings collection does not exist in PocketBase');
        collectionExists = false;
      } else {
        console.warn('Could not load settings, using defaults:', error);
      }
    }
    if (id !== this.loadId || this.isDestroying) return;
    this.collectionExists = collectionExists;
    this.rawSettings = record;
    this.isLoading = false;
    this.isLoaded = true;
    this.apply();
  };

  refreshSettings = () => this.load();

  updateSettings = async (data: Partial<AppSettings>): Promise<boolean> => {
    try {
      this.rawSettings = this.rawSettings
        ? await collections
            .settings()
            .update<Settings>(this.rawSettings.id, data)
        : await collections
            .settings()
            .create<Settings>({ ...DEFAULT_SETTINGS, ...data });
      this.apply();
      return true;
    } catch (error) {
      console.error('Failed to update settings:', error);
      this.toast.error('Einstellungen konnten nicht gespeichert werden');
      return false;
    }
  };

  loadPublic = async () => {
    let record: Settings | undefined;
    try {
      const result = await collections.settings().getList<Settings>(1, 1);
      record = result.items[0];
    } catch (error) {
      console.warn('Could not load public settings:', error);
    }
    if (this.isDestroying) return;
    this.publicSettings = settingsFromRecord(record);
    // resolved now: during a login attempt the client points at the typed server
    this.publicLogoUrl = record?.logo
      ? pb.files.getURL(record, record.logo)
      : null;
  };

  // inline styles on <html>, which win over the stylesheet's :root values
  private apply() {
    const { primary_color, app_name, tagline, favicon } = this.settings;
    if (primary_color) applyPrimaryColor(primary_color);
    document.title = tagline ? `${app_name} - ${tagline}` : app_name;
    updateFavicon(this.getFileUrl(favicon));
  }
}

declare module '@ember/service' {
  interface Registry {
    settings: SettingsService;
  }
}
