import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { type Registry as Services, service } from '@ember/service';
import { t } from 'ember-intl';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import type RouterService from '@ember/routing/router-service';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import {
  getServerUrl,
  isValidPocketBaseUrl,
  pb,
} from '@/lib/pocketbase/client';
import type AuthService from '@/services/auth';
import type SettingsService from '@/services/settings';
import { htmlSafe } from '@ember/template';
import type ToastService from '@/services/toast';
import Activity from '~icons/lucide/activity';
import ArrowRight from '~icons/lucide/arrow-right';
import ExternalLink from '~icons/lucide/external-link';

const fieldClass =
  'h-12 w-full border-2 border-primary-foreground/40 bg-primary-foreground/10 px-4 text-base text-primary-foreground placeholder:text-primary-foreground/50 outline-none transition-colors focus:border-primary-foreground focus:bg-primary-foreground/20 disabled:opacity-60';
const labelClass =
  'font-mono text-xs font-semibold uppercase tracking-widest text-primary-foreground/80';
const markClass =
  'pointer-events-none absolute h-3 w-3 select-none text-primary-foreground/50 before:absolute before:left-1/2 before:top-0 before:h-full before:w-px before:bg-current after:absolute after:left-0 after:top-1/2 after:h-px after:w-full after:bg-current';
const year = new Date().getFullYear();
const version = __APP_VERSION__;

/**
 * Login: server URL plus superuser credentials. A split screen: the brand
 * colour with the name and the form on the left, a dark panel on the right,
 * the logo on the seam. Below `md` only the left half is shown.
 */
export default class LoginPage extends Component {
  @service declare auth: AuthService;
  @service declare intl: Services['intl'];
  @service declare router: RouterService;
  @service declare settings: SettingsService;
  @service declare toast: ToastService;

  // the URL of the last successful login, or the default
  @tracked serverUrl = getServerUrl();
  @tracked username = '';
  @tracked password = '';
  @tracked isLoading = false;
  @tracked pictures: string[] = [];

  constructor(owner: Owner, args: object) {
    super(owner, args);
    void this.settings.loadPublic();
    void this.loadPictures();
  }

  // item pictures of the remembered server: `item_public` and its files are
  // readable without a login. Without them the panel keeps its pattern.
  loadPictures = async () => {
    let pictures: string[];
    try {
      const result = await pb
        .collection('item_public')
        .getList<{ id: string; images: string[] }>(1, 24, {
          filter: 'images:length > 0',
          sort: '@random',
          fields: 'id,collectionId,collectionName,images',
          skipTotal: true,
          requestKey: null,
        });
      pictures = result.items.map((item) =>
        pb.files.getURL(item, item.images[0], { thumb: '512x512f' }),
      );
    } catch {
      return;
    }
    if (isDestroying(this) || isDestroyed(this)) return;
    this.pictures = pictures;
  };

  // branding of the remembered server, readable without login
  get branding() {
    return this.settings.publicSettings;
  }

  // the remembered server's colour; the settings service applies it only after login
  get colour() {
    const colour = this.branding.primary_color;
    return /^[\w\s.%(),/#-]+$/.test(colour ?? '')
      ? htmlSafe(`--primary: ${colour}`)
      : undefined;
  }

  get logoUrl() {
    return this.settings.publicLogoUrl ?? '/smile.svg';
  }

  setServerUrl = (event: Event) =>
    (this.serverUrl = (event.target as HTMLInputElement).value);
  setUsername = (event: Event) =>
    (this.username = (event.target as HTMLInputElement).value);
  setPassword = (event: Event) =>
    (this.password = (event.target as HTMLInputElement).value);

  submit = async (event: SubmitEvent) => {
    event.preventDefault();
    const url = this.serverUrl.trim();

    if (!url || !this.username || !this.password) {
      this.toast.error(this.intl.t('login.error.missing-fields'));
      return;
    }
    // http(s) only: `new URL()` alone accepts javascript:, data: and file:
    if (!isValidPocketBaseUrl(url)) {
      this.toast.error(this.intl.t('login.error.invalid-url'));
      return;
    }

    this.isLoading = true;
    // the URL is stored only when the server accepts the login
    const result = await this.auth.login(this.username, this.password, url);
    this.isLoading = false;

    if (result.success) {
      this.toast.success(this.intl.t('login.success'));
      this.router.transitionTo('dashboard');
    } else {
      this.toast.error(result.error || this.intl.t('login.error.failed'));
    }
  };

  <template>
    <div
      class="relative grid min-h-screen md:grid-cols-2"
      style={{this.colour}}
    >
      <section
        class="relative flex min-h-screen flex-col justify-between gap-12 bg-primary p-8 text-primary-foreground [--ring:var(--primary-foreground)] sm:p-14"
      >
        <span
          class="{{markClass}} left-3 top-3 sm:left-6 sm:top-6"
          aria-hidden="true"
        ></span>
        <span
          class="{{markClass}} right-3 top-3 sm:right-6 sm:top-6"
          aria-hidden="true"
        ></span>
        <span
          class="{{markClass}} right-6 top-1/2 hidden md:block"
          aria-hidden="true"
        ></span>

        <header>
          <h1
            class="font-['Univers_LT_Std_Condensed',var(--font-sans)] text-6xl font-bold uppercase leading-[0.85] tracking-tight break-words sm:text-8xl"
          >{{this.branding.app_name}}</h1>
          <p class="mt-4 font-mono text-sm uppercase tracking-widest">
            {{if
              this.branding.tagline
              this.branding.tagline
              (t "login.default-tagline")
            }}
          </p>
        </header>

        <form
          class="flex w-full max-w-sm flex-col gap-5"
          {{on "submit" this.submit}}
        >
          <div class="flex flex-col gap-2">
            <label for="serverUrl" class={{labelClass}}>{{t
                "login.server"
              }}</label>
            {{! template-lint-disable no-autofocus-attribute }}
            <input
              id="serverUrl"
              type="url"
              placeholder="https://leihlokal.de"
              class={{fieldClass}}
              value={{this.serverUrl}}
              disabled={{this.isLoading}}
              autocomplete="url"
              autofocus
              {{on "input" this.setServerUrl}}
            />
          </div>

          <div class="flex flex-col gap-2">
            <label for="username" class={{labelClass}}>{{t
                "login.username"
              }}</label>
            {{! template-lint-disable no-potential-path-strings }}
            <input
              id="username"
              type="text"
              placeholder="admin@leihlokal.de"
              class={{fieldClass}}
              value={{this.username}}
              disabled={{this.isLoading}}
              autocomplete="username"
              {{on "input" this.setUsername}}
            />
          </div>

          <div class="flex flex-col gap-2">
            <label for="password" class={{labelClass}}>{{t
                "login.password"
              }}</label>
            <input
              id="password"
              type="password"
              placeholder="••••••••"
              class={{fieldClass}}
              value={{this.password}}
              disabled={{this.isLoading}}
              autocomplete="current-password"
              {{on "input" this.setPassword}}
            />
          </div>

          <button
            type="submit"
            class="group mt-2 flex h-12 w-full items-center justify-between bg-primary-foreground px-4 text-base font-bold uppercase tracking-wide text-primary outline-none transition-colors hover:bg-primary-foreground/90 focus-visible:ring-4 focus-visible:ring-primary-foreground/50 disabled:opacity-60"
            disabled={{this.isLoading}}
          >
            {{#if this.isLoading}}
              {{t "login.connecting"}}
              <Activity class="h-5 w-5 animate-spin" />
            {{else}}
              {{t "login.submit"}}
              <ArrowRight
                class="h-5 w-5 transition-transform group-hover:translate-x-1"
              />
            {{/if}}
          </button>

          <p
            class="font-mono text-xs uppercase tracking-widest text-primary-foreground/70"
          >
            &copy;
            {{year}}
            {{this.branding.copyright_holder}}
            <span class="ml-3 tabular-nums">v{{version}}</span>
          </p>
        </form>
      </section>

      <section
        class="relative hidden flex-col justify-end overflow-hidden bg-foreground p-14 text-background md:flex"
      >
        {{#if this.pictures.length}}
          <div
            class="absolute inset-0 grid grid-cols-3 content-start lg:grid-cols-4"
            aria-hidden="true"
          >
            {{#each this.pictures as |picture|}}
              <img
                src={{picture}}
                alt=""
                loading="lazy"
                decoding="async"
                class="aspect-square w-full object-cover grayscale"
              />
            {{/each}}
          </div>
          <div
            class="absolute inset-0 bg-foreground/70"
            aria-hidden="true"
          ></div>
        {{/if}}
        <div
          class="absolute inset-0 bg-[radial-gradient(color-mix(in_oklab,var(--background)_22%,transparent)_1px,transparent_1px)] [background-size:24px_24px]"
          aria-hidden="true"
        ></div>
        <div
          class="absolute -right-40 -top-40 h-[640px] w-[640px] border border-background/20"
          aria-hidden="true"
        ></div>
        <div
          class="absolute -right-10 -top-10 h-[380px] w-[380px] border border-background/20"
          aria-hidden="true"
        ></div>

        <div class="relative max-w-sm space-y-2 text-sm">
          <p class="text-background/70">
            {{t "login.backend-note"}}
          </p>
          <a
            href="https://github.com/leih-lokal/leihbackend"
            target="_blank"
            rel="noopener noreferrer"
            class="inline-flex items-center gap-1 font-mono text-xs uppercase tracking-widest text-background underline-offset-4 hover:underline"
          >
            {{t "login.backend-docs"}}
            <ExternalLink class="h-3 w-3" />
          </a>
        </div>
      </section>

      {{! the logo on the seam between the halves; white, so any logo shows }}
      <div
        class="absolute left-1/2 top-1/2 hidden h-24 w-24 -translate-x-1/2 -translate-y-1/2 items-center justify-center bg-primary-foreground md:flex"
        aria-hidden="true"
      >
        <img src={{this.logoUrl}} alt="" class="h-14 w-14 object-contain" />
      </div>
    </div>
  </template>
}
