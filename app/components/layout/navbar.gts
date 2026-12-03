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
import { cn } from '@/lib/utils';
import type SettingsService from '@/services/settings';
import type UiService from '@/services/ui';
import type AuthService from '@/services/auth';
import AlertCircle from '~icons/lucide/circle-alert';
import ArrowRight from '~icons/lucide/arrow-right';
import BarChart3 from '~icons/lucide/chart-column';
import Calendar from '~icons/lucide/calendar';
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
  label: string;
}

const navigationItems: NavItem[] = [
  { route: 'dashboard', icon: LayoutDashboard, label: 'Dashboard' },
  { route: 'customers', icon: Users, label: 'Nutzer:innen' },
  { route: 'items', icon: Package, label: 'Gegenstände' },
  { route: 'rentals', icon: ClipboardList, label: 'Leihvorgänge' },
  { route: 'reservations', icon: Calendar, label: 'Reservierungen' },
  { route: 'bookings', icon: CalendarRange, label: 'Buchungen' },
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
    return this.today.toLocaleDateString('de-DE', {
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
          title="Doppelklick für Sequential Mode"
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
                title="Reservierungen sind in den Einstellungen deaktiviert"
              >
                <item.icon class="flex-shrink-0 h-4 w-4" />
                <span>{{item.label}}</span>
              </span>
            {{else}}
              <LinkTo @route={{item.route}} class={{this.linkClass item}}>
                <item.icon class="flex-shrink-0 h-4 w-4" />
                <span>{{item.label}}</span>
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
                aria-label="Mehr Optionen"
                {{trigger.modifiers}}
              >
                <Menu class="h-5 w-5" />
              </Button>
            </PopoverTrigger>
            <PopoverContent
              @align="end"
              @sideOffset={{8}}
              @class="w-[calc(100vw-2rem)] max-w-[520px] p-0"
              aria-label="Navigations-Menü"
            >
              <div class="p-4 space-y-4">
                <section>
                  <h3
                    class="text-xs font-semibold text-muted-foreground uppercase tracking-wide mb-3 px-1"
                  >Mehr Aktionen</h3>
                  <ul
                    role="list"
                    class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3"
                  >
                    <MenuTile
                      @icon={{Search}}
                      @label="Suchen"
                      @description="Suche nach Nutzer, Gegenstand, oder Leihvorgang."
                      @keys={{keysOS}}
                      @onClick={{this.openCommandMenu}}
                    />
                    <MenuTile
                      @icon={{Zap}}
                      @label="Finden"
                      @description="Finde eine ID-Nummer im System."
                      @keys={{keysOF}}
                      @onClick={{this.openQuickFind}}
                    />
                    <MenuTile
                      @icon={{Layers}}
                      @label="Eintragen"
                      @description="Trage einen neuen Leihvorgang schnell ein."
                      @keys={{keysOO}}
                      @onClick={{this.openSequentialMode}}
                    />
                  </ul>
                </section>

                <section>
                  <h3
                    class="text-xs font-semibold text-muted-foreground uppercase tracking-wide mb-3 px-1"
                  >Werkzeuge</h3>
                  <ul
                    role="list"
                    class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3"
                  >
                    <MenuTile
                      @icon={{AlertCircle}}
                      @label="Überfällige Ausleihen"
                      @description="Sieh dir schnell alle überfälligen Ausleihen an."
                      @keys={{keysGO}}
                      @onClick={{fn this.goTo "overdue"}}
                    />
                    <MenuTile
                      @icon={{BarChart3}}
                      @label="Inventaranalyse"
                      @description="Sieh dir an, welche Gegenstände beliebt sind, und welche nicht genutzt werden."
                      @keys={{keysGI}}
                      @onClick={{fn this.goTo "items-analytics"}}
                    />
                    <MenuTile
                      @icon={{ClipboardCheck}}
                      @label="Systemcheck"
                      @description="Prüfe die Leihumschläge gegen die Informationen in der Datenbank."
                      @keys={{keysGS}}
                      @onClick={{fn this.goTo "system-check"}}
                    />
                    <MenuTile
                      @icon={{Tag}}
                      @label="Label Designer"
                      @description="Erstelle und drucke Etiketten für Gegenstände."
                      @keys={{keysGP}}
                      @onClick={{fn this.goTo "label-designer"}}
                    />
                  </ul>
                </section>

                <section>
                  <h3
                    class="text-xs font-semibold text-muted-foreground uppercase tracking-wide mb-3 px-1"
                  >System</h3>
                  <ul
                    role="list"
                    class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3"
                  >
                    <MenuTile
                      @icon={{FileText}}
                      @label="Logs"
                      @description="Sieh dir alle Kommunikation mit dem Server an."
                      @keys={{keysGL}}
                      @onClick={{fn this.goTo "logs"}}
                    />
                    <MenuTile
                      @icon={{Keyboard}}
                      @label="Tastaturkürzel"
                      @description="Sieh eine Liste aller Kurzbefehle an."
                      @keys={{keysSlash}}
                      @onClick={{this.openShortcuts}}
                    />
                    <MenuTile
                      @icon={{LogOut}}
                      @label="Trennen"
                      @description="Trenne LLKA-V2 vom Server."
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
                    Konfiguration
                  </LinkTo>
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
