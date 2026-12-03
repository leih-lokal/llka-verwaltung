/**
 * UI language: which locale is active, where the choice is kept, and access to
 * translations from plain modules (constants, formatters, print templates)
 * that can't inject the intl service.
 *
 * The choice is per browser (localStorage). Without a stored choice the
 * browser's languages decide, falling back to German.
 */
import type { IntlService } from 'ember-intl';
import { de, enUS, type Locale as DateFnsLocale } from 'date-fns/locale';

export const LOCALES = ['de-de', 'en-us'] as const;
export type AppLocale = (typeof LOCALES)[number];
export const DEFAULT_LOCALE: AppLocale = 'de-de';

const STORAGE_KEY = 'ui_locale';

function isAppLocale(value: unknown): value is AppLocale {
  return LOCALES.includes(value as AppLocale);
}

/** The locale stored in this browser, if any. */
export function storedLocale(): AppLocale | null {
  try {
    const value = localStorage.getItem(STORAGE_KEY);
    return isAppLocale(value) ? value : null;
  } catch {
    return null;
  }
}

/** Remember the locale in this browser. */
export function storeLocale(locale: AppLocale): void {
  try {
    localStorage.setItem(STORAGE_KEY, locale);
  } catch {
    // storage blocked: the choice lasts until reload
  }
}

/** Maps a browser language tag (de, de-AT, en-GB, …) to a supported locale. */
function fromLanguageTag(tag: string): AppLocale | null {
  const language = tag.toLowerCase().split('-')[0];
  if (language === 'de') return 'de-de';
  if (language === 'en') return 'en-us';
  return null;
}

/** Stored choice, else the first supported browser language, else German. */
export function detectLocale(): AppLocale {
  const stored = storedLocale();
  if (stored) return stored;
  const languages =
    typeof navigator === 'undefined'
      ? []
      : navigator.languages?.length
        ? navigator.languages
        : [navigator.language];
  for (const tag of languages) {
    const locale = tag ? fromLanguageTag(tag) : null;
    if (locale) return locale;
  }
  return DEFAULT_LOCALE;
}

let intlService: IntlService | undefined;

/** Called once at boot (application route) after the translations are added. */
export function connectIntl(intl: IntlService): void {
  intlService = intl;
}

/** Active locale; German until the intl service is connected. */
export function currentLocale(): AppLocale {
  const locale = intlService?.primaryLocale;
  return isAppLocale(locale) ? locale : DEFAULT_LOCALE;
}

/** date-fns locale matching the active UI locale. */
export function dateFnsLocale(): DateFnsLocale {
  return currentLocale() === 'en-us' ? enUS : de;
}

/**
 * Translate outside components. Reads the intl service's tracked locale, so
 * templates calling it update when the locale changes. Returns the key if the
 * service isn't connected yet (never the case once the app has booted).
 */
export function translate(
  key: string,
  options?: Parameters<IntlService['t']>[1],
): string {
  return intlService ? intlService.t(key, options) : key;
}

/**
 * Switch the UI language: remember it and reload, so module-level labels,
 * cached list configs and formatters all pick up the new locale at once.
 */
export function changeLocale(locale: AppLocale): void {
  if (locale === currentLocale()) return;
  storeLocale(locale);
  window.location.reload();
}

/** Language names in their own language, for the switcher. */
export const LOCALE_NAMES: Record<AppLocale, string> = {
  'de-de': 'Deutsch',
  'en-us': 'English',
};

/**
 * A label map whose values are translated when read, not when the module
 * loads (modules load before the locale is set). `Object.entries` and
 * `record[key]` both work as with a plain object.
 */
export function translatedRecord<K extends string>(
  prefix: string,
  keys: readonly K[],
): Record<K, string> {
  const record = {} as Record<K, string>;
  for (const key of keys) {
    Object.defineProperty(record, key, {
      enumerable: true,
      get: () => translate(`${prefix}.${key}`),
    });
  }
  return record;
}

/** Select/filter options whose labels are translated when read. */
export function translatedOptions<V extends string>(
  values: readonly V[],
  keyOf: (value: V) => string,
): { value: V; readonly label: string }[] {
  return values.map((value) => ({
    value,
    get label() {
      return translate(keyOf(value));
    },
  }));
}
