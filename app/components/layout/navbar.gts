import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { service } from '@ember/service';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { LinkTo } from '@ember/routing';
import { modifier } from 'ember-modifier';
import type RouterService from '@ember/routing/router-service';
import type { TOC } from '@ember/component/template-only';
import type { ComponentLike } from '@glint/template';
import { Button } from '@/components/ui/button';
import {
  Popover,
  PopoverContent,
  PopoverTrigger,
} from '@/components/ui/popover';
import { t } from 'ember-intl';
import { cn } from '@/lib/utils';
import {
  LOCALES,
  LOCALE_NAMES,
  changeLocale,
  currentLocale,
  type AppLocale,
} from '@/lib/i18n';
import type SettingsService from '@/services/settings';
import type UiService from '@/services/ui';
import type AuthService from '@/services/auth';
import AlertCircle from '~icons/lucide/circle-alert';
import ArrowRight from '~icons/lucide/arrow-right';
import BarChart3 from '~icons/lucide/chart-column';
import Calendar from '~icons/lucide/calendar';
import Languages from '~icons/lucide/languages';
import CalendarRange from '~icons/lucide/calendar-range';
import ClipboardCheck from '~icons/lucide/clipboard-check';
import ClipboardList from '~icons/lucide/clipboard-list';
import FileText from '~icons/lucide/file-text';
import Keyboard from '~icons/lucide/keyboard';
import Layers from '~icons/lucide/layers';
import LayoutDashboard from '~icons/lucide/layout-dashboard';
import LogOut from '~icons/lucide/log-out';
import Menu from '~icons/lucide/menu';
import Package from '~icons/lucide/package';
import Search from '~icons/lucide/search';
import Settings from '~icons/lucide/settings';
import Tag from '~icons/lucide/tag';
import Users from '~icons/lucide/users';
import Zap from '~icons/lucide/zap';

type Icon = ComponentLike<{ Element: SVGElement }>;

interface NavItem {
  route: string;
  icon: Icon;
  /** Translation key of the link text */
  label: string;
}

const navigationItems: NavItem[] = [
  { route: 'dashboard', icon: LayoutDashboard, label: 'nav.dashboard' },
  { route: 'customers', icon: Users, label: 'nav.customers' },
  { route: 'items', icon: Package, label: 'nav.items' },
  { route: 'rentals', icon: ClipboardList, label: 'nav.rentals' },
  { route: 'reservations', icon: Calendar, label: 'nav.reservations' },
  { route: 'bookings', icon: CalendarRange, label: 'nav.bookings' },
];

interface MenuTileSignature {
  Args: {
    icon: Icon;
    label: string;
    description: string;
    keys?: string[];
    onClick?: () => void;
  };
}

const version = __APP_VERSION__;
const isFirst = (index: number) => index === 0;
const tileLabel = (label: string, description: string) =>
  `${label}: ${description}`;

/** One tile of the overflow menu. Pages the mock does not have are buttons without an action. */
const MenuTile: TOC<MenuTileSignature> = <template>
  <li>
    <button
      type="button"
      class="group flex flex-col p-3 rounded-lg border bg-card hover:bg-accent transition-colors cursor-pointer text-left h-full w-full"
      aria-label={{tileLabel @label @description}}
      {{on "click" (if @onClick @onClick noop)}}
    >
      <div
        class="text-primary group-hover:text-accent-foreground transition-colors mb-2"
      >
        <@icon class="h-4 w-4" />
      </div>
      <div
        class="font-semibold text-sm mb-1 group-hover:text-accent-foreground transition-colors"
      >
        {{@label}}
      </div>
      <div
        class="text-xs text-muted-foreground group-hover:text-accent-foreground/80 transition-colors mb-2 hyphens-auto"
      >
        {{@description}}
      </div>
      {{#if @keys}}
        <div class="flex items-center gap-0.5 mt-auto">
          {{#each @keys as |key index|}}
            {{#unless (isFirst index)}}
              <ArrowRight
                class="h-4 w-4 text-muted-foreground group-hover:text-accent-foreground/60 transition-colors"
              />
            {{/unless}}
            <kbd
              class="px-1.5 py-0.5 text-[12px] font-mono font-medium bg-muted group-hover:bg-accent-foreground/10 group-hover:text-accent-foreground transition-colors rounded"
            >{{key}}</kbd>
          {{/each}}
        </div>
      {{/if}}
    </button>
  </li>
</template>;

function noop() {}

const everyMinute = modifier((_element: HTMLElement, [tick]: [() => void]) => {
  const timer = window.setInterval(tick, 60_000);
  return () => window.clearInterval(timer);
});

/** The top bar: logo, the six main links, date, and the overflow menu. */
export default class Navbar extends Component<{ Blocks: { default: [] } }> {
  @service declare router: RouterService;
  @service declare settings: SettingsService;
  @service declare ui: UiService;
  @service declare auth: AuthService;

  @tracked menuOpen = false;
  @tracked today = new Date();

  get dateText() {
    return this.today.toLocaleDateString(currentLocale(), {
      day: '2-digit',
      month: '2-digit',
      year: '2-digit',
    });
  }

  linkClass = (item: NavItem) => {
    const current = this.router.currentRouteName ?? '';
    const active =
      current === item.route ||
      current.startsWith(`${item.route}.`) ||
      Boolean(this.router.currentURL?.startsWith(`/${item.route}/`));
    return cn(
      'flex items-center gap-2 px-4 py-2 font-medium transition-colors border',
      active
        ? 'border-primary bg-primary/90 text-white text-base'
        : 'border-transparent text-foreground/80 hover:text-foreground hover:bg-muted/50 text-base',
    );
  };

  disabled = (item: NavItem) =>
    item.route === 'reservations' && !this.settings.reservations_enabled;

  tick = () => (this.today = new Date());
  setMenuOpen = (open: boolean) => (this.menuOpen = open);

  openCommandMenu = () => {
    this.menuOpen = false;
    this.ui.commandMenuOpen = true;
  };

  openQuickFind = () => {
    this.menuOpen = false;
    this.ui.quickFindOpen = true;
  };

  openSequentialMode = () => {
    this.menuOpen = false;
    this.ui.sequentialModeOpen = true;
  };

  closeMenu = () => {
    this.menuOpen = false;
  };

  goTo = (route: string) => {
    this.menuOpen = false;
    void this.router.transitionTo(route);
  };

  isCurrentLocale = (locale: AppLocale) => locale === currentLocale();
  localeName = (locale: AppLocale) => LOCALE_NAMES[locale];
  selectLocale = (locale: AppLocale) => changeLocale(locale);

  openShortcuts = () => {
    this.menuOpen = false;
    this.ui.shortcutsOpen = true;
  };

  <template>
    <nav
      class="fixed top-0 left-0 right-0 z-50 h-16 border-b-2 border-primary bg-background"
    >
      <div class="flex h-full items-center px-4">
        {{! template-lint-disable no-invalid-interactive }}
        <div
          class="flex items-center cursor-pointer"
          title={{t "nav.sequential-mode-hint"}}
          {{on "dblclick" this.openSequentialMode}}
        >
          <LinkTo @route="dashboard" class="flex items-center">
            <img
              src={{this.settings.logoUrl}}
              alt={{this.settings.app_name}}
              width="40"
              height="40"
              class="h-10 w-10 object-contain"
            />
          </LinkTo>
        </div>

        <div class="ml-8 flex flex-1 items-center space-x-1">
          {{#each navigationItems as |item|}}
            {{#if (this.disabled item)}}
              <span
                class="flex items-center gap-2 px-4 py-2 font-medium transition-colors border cursor-not-allowed border-transparent text-muted-foreground/50 text-base"
                title={{t "nav.reservations-disabled"}}
              >
                <item.icon class="flex-shrink-0 h-4 w-4" />
                <span>{{t item.label}}</span>
              </span>
            {{else}}
              <LinkTo @route={{item.route}} class={{this.linkClass item}}>
                <item.icon class="flex-shrink-0 h-4 w-4" />
                <span>{{t item.label}}</span>
              </LinkTo>
            {{/if}}
          {{/each}}
        </div>

        <div class="flex flex-col items-end mr-4 text-sm">
          <div
            class="font-mono"
            {{everyMinute this.tick}}
          >{{this.dateText}}</div>
        </div>

        {{yield}}

        <div class="flex ml-2 items-center">
          <Popover @open={{this.menuOpen}} @onOpenChange={{this.setMenuOpen}}>
            <PopoverTrigger @asChild={{true}} as |trigger|>
              <Button
                @variant="ghost"
                @size="icon"
                aria-label={{t "nav.menu.open"}}
                {{trigger.modifiers}}
              >
                <Menu class="h-5 w-5" />
              </Button>
            </PopoverTrigger>
            <PopoverContent
              @align="end"
              @sideOffset={{8}}
              @class="w-[calc(100vw-2rem)] max-w-[520px] p-0"
              aria-label={{t "nav.menu.label"}}
            >
              <div class="p-4 space-y-4">
                <section>
                  <h3
                    class="text-xs font-semibold text-muted-foreground uppercase tracking-wide mb-3 px-1"
                  >{{t "nav.menu.actions"}}</h3>
                  <ul
                    role="list"
                    class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3"
                  >
                    <MenuTile
                      @icon={{Search}}
                      @label={{t "nav.menu.search.label"}}
                      @description={{t "nav.menu.search.description"}}
                      @keys={{keysOS}}
                      @onClick={{this.openCommandMenu}}
                    />
                    <MenuTile
                      @icon={{Zap}}
                      @label={{t "nav.menu.find.label"}}
                      @description={{t "nav.menu.find.description"}}
                      @keys={{keysOF}}
                      @onClick={{this.openQuickFind}}
                    />
                    <MenuTile
                      @icon={{Layers}}
                      @label={{t "nav.menu.sequential-mode.label"}}
                      @description={{t "nav.menu.sequential-mode.description"}}
                      @keys={{keysOO}}
                      @onClick={{this.openSequentialMode}}
                    />
                  </ul>
                </section>

                <section>
                  <h3
                    class="text-xs font-semibold text-muted-foreground uppercase tracking-wide mb-3 px-1"
                  >{{t "nav.menu.tools"}}</h3>
                  <ul
                    role="list"
                    class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3"
                  >
                    <MenuTile
                      @icon={{AlertCircle}}
                      @label={{t "nav.menu.overdue.label"}}
                      @description={{t "nav.menu.overdue.description"}}
                      @keys={{keysGO}}
                      @onClick={{fn this.goTo "overdue"}}
                    />
                    <MenuTile
                      @icon={{BarChart3}}
                      @label={{t "nav.menu.analytics.label"}}
                      @description={{t "nav.menu.analytics.description"}}
                      @keys={{keysGI}}
                      @onClick={{fn this.goTo "items-analytics"}}
                    />
                    <MenuTile
                      @icon={{ClipboardCheck}}
                      @label={{t "nav.menu.system-check.label"}}
                      @description={{t "nav.menu.system-check.description"}}
                      @keys={{keysGS}}
                      @onClick={{fn this.goTo "system-check"}}
                    />
                    <MenuTile
                      @icon={{Tag}}
                      @label={{t "nav.menu.label-designer.label"}}
                      @description={{t "nav.menu.label-designer.description"}}
                      @keys={{keysGP}}
                      @onClick={{fn this.goTo "label-designer"}}
                    />
                  </ul>
                </section>

                <section>
                  <h3
                    class="text-xs font-semibold text-muted-foreground uppercase tracking-wide mb-3 px-1"
                  >{{t "nav.menu.system"}}</h3>
                  <ul
                    role="list"
                    class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3"
                  >
                    <MenuTile
                      @icon={{FileText}}
                      @label={{t "nav.menu.logs.label"}}
                      @description={{t "nav.menu.logs.description"}}
                      @keys={{keysGL}}
                      @onClick={{fn this.goTo "logs"}}
                    />
                    <MenuTile
                      @icon={{Keyboard}}
                      @label={{t "nav.menu.shortcuts.label"}}
                      @description={{t "nav.menu.shortcuts.description"}}
                      @keys={{keysSlash}}
                      @onClick={{this.openShortcuts}}
                    />
                    <MenuTile
                      @icon={{LogOut}}
                      @label={{t "nav.menu.disconnect.label"}}
                      @description={{t "nav.menu.disconnect.description"}}
                      @onClick={{this.auth.logout}}
                    />
                  </ul>
                </section>

                <div
                  class="border-t pt-3 mt-2 flex items-center justify-between gap-2"
                >
                  <span
                    class="text-[10px] font-mono text-muted-foreground/80 tabular-nums"
                  >v{{version}}</span>
                  <LinkTo
                    @route="settings"
                    class="text-xs text-muted-foreground hover:text-foreground transition-colors flex items-center gap-1"
                    {{on "click" this.closeMenu}}
                  >
                    <Settings class="h-3 w-3" />
                    {{t "nav.menu.configuration"}}
                  </LinkTo>
                </div>
                <div
                  class="flex items-center justify-end gap-2 text-xs text-muted-foreground"
                  role="group"
                  aria-label={{t "nav.menu.language"}}
                >
                  <Languages class="h-3 w-3" aria-hidden="true" />
                  {{#each LOCALES as |locale|}}
                    <button
                      type="button"
                      class={{if
                        (this.isCurrentLocale locale)
                        "font-semibold text-foreground"
                        "hover:text-foreground transition-colors cursor-pointer"
                      }}
                      aria-pressed={{if
                        (this.isCurrentLocale locale)
                        "true"
                        "false"
                      }}
                      {{on "click" (fn this.selectLocale locale)}}
                    >{{this.localeName locale}}</button>
                  {{/each}}
                </div>
              </div>
            </PopoverContent>
          </Popover>
        </div>
      </div>
    </nav>
  </template>
}

const keysOS = ['O', 'S'];
const keysOF = ['O', 'F'];
const keysOO = ['O', 'O'];
const keysGO = ['G', 'O'];
const keysGI = ['G', 'I'];
const keysGS = ['G', 'S'];
const keysGP = ['G', 'P'];
const keysGL = ['G', 'L'];
const keysSlash = ['/'];
