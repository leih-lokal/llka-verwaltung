/**
 * Dashboard View Menu
 * Dropdown menu for toggling visibility of dashboard components
 */
import Component from '@glimmer/component';
import { service } from '@ember/service';
import { fn, get } from '@ember/helper';
import type { ComponentLike } from '@glint/template';
import { Button } from '@/components/ui/button';
import {
  DropdownMenu,
  DropdownMenuCheckboxItem,
  DropdownMenuContent,
  DropdownMenuLabel,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from '@/components/ui/dropdown-menu';
import type {
  ComponentState,
  DashboardComponent,
} from '@/lib/dashboard/preferences';
import type SettingsService from '@/services/settings';
import AlertCircle from '~icons/lucide/circle-alert';
import BarChart3 from '~icons/lucide/chart-column';
import Calendar from '~icons/lucide/calendar';
import ClipboardList from '~icons/lucide/clipboard-list';
import Eye from '~icons/lucide/eye';
import StickyNote from '~icons/lucide/sticky-note';

type Icon = ComponentLike<{ Element: SVGElement }>;

const COMPONENT_LABELS: {
  component: DashboardComponent;
  label: string;
  icon: Icon;
}[] = [
  {
    component: 'overdue-alert',
    label: 'Überfällige Ausleihen',
    icon: AlertCircle,
  },
  { component: 'due-this-week', label: 'Fällig diese Woche', icon: Calendar },
  { component: 'today-activity', label: 'Heutige Aktivität', icon: BarChart3 },
  {
    component: 'todays-reservations',
    label: 'Heutige Reservierungen',
    icon: Calendar,
  },
  {
    component: 'active-rentals',
    label: 'Aktive Ausleihen',
    icon: ClipboardList,
  },
  { component: 'dashboard-notes', label: 'Notizen', icon: StickyNote },
  { component: 'stats-chart', label: 'Statistiken', icon: BarChart3 },
];

export interface DashboardViewMenuSignature {
  Args: {
    visibility: ComponentState;
    onToggleVisibility: (component: DashboardComponent) => void;
  };
}

export class DashboardViewMenu extends Component<DashboardViewMenuSignature> {
  @service declare settings: SettingsService;

  get entries() {
    return COMPONENT_LABELS.filter(
      (entry) =>
        entry.component !== 'todays-reservations' ||
        this.settings.reservations_enabled,
    );
  }

  <template>
    <DropdownMenu>
      <DropdownMenuTrigger @asChild={{true}} as |trigger|>
        <Button @variant="outline" @size="sm" {{trigger.modifiers}}>
          <Eye class="mr-2 h-4 w-4" />
          Ansicht
        </Button>
      </DropdownMenuTrigger>
      <DropdownMenuContent @align="end" @class="w-56">
        <DropdownMenuLabel>Dashboard Komponenten</DropdownMenuLabel>
        <DropdownMenuSeparator />
        {{#each this.entries key="component" as |entry|}}
          <DropdownMenuCheckboxItem
            @checked={{get @visibility entry.component}}
            @onCheckedChange={{fn @onToggleVisibility entry.component}}
          >
            <entry.icon class="mr-2 h-4 w-4" />
            {{entry.label}}
          </DropdownMenuCheckboxItem>
        {{/each}}
      </DropdownMenuContent>
    </DropdownMenu>
  </template>
}
