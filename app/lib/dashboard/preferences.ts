/**
 * Dashboard preferences: visibility and collapse state of the dashboard
 * components, persisted in localStorage (hooks/use-dashboard-preferences.ts)
 */
import { tracked } from '@glimmer/tracking';

export type DashboardComponent =
  | 'todays-reservations'
  | 'active-rentals'
  | 'dashboard-notes'
  | 'stats-chart'
  | 'overdue-alert'
  | 'due-this-week'
  | 'today-activity';

export type ComponentState = Record<DashboardComponent, boolean>;

const VISIBILITY_KEY = 'dashboard_component_visibility';
const COLLAPSED_KEY = 'dashboard_component_collapsed';

const DEFAULT_VISIBILITY: ComponentState = {
  'todays-reservations': true,
  'active-rentals': true,
  'dashboard-notes': true,
  'stats-chart': true,
  'overdue-alert': false,
  'due-this-week': false,
  'today-activity': false,
};

const DEFAULT_COLLAPSED: ComponentState = {
  'todays-reservations': false,
  'active-rentals': false,
  'dashboard-notes': false,
  'stats-chart': false,
  'overdue-alert': false,
  'due-this-week': false,
  'today-activity': false,
};

function loadState(key: string, defaults: ComponentState): ComponentState {
  try {
    const stored = localStorage.getItem(key);
    if (!stored) return defaults;
    // Merge with defaults to handle new components
    return { ...defaults, ...(JSON.parse(stored) as Partial<ComponentState>) };
  } catch (error) {
    console.error(`Failed to load ${key} from localStorage:`, error);
    return defaults;
  }
}

function saveState(key: string, state: ComponentState): void {
  try {
    localStorage.setItem(key, JSON.stringify(state));
  } catch (error) {
    console.error(`Failed to save ${key} to localStorage:`, error);
  }
}

export class DashboardPreferences {
  @tracked componentVisibility = loadState(VISIBILITY_KEY, DEFAULT_VISIBILITY);
  @tracked componentCollapsed = loadState(COLLAPSED_KEY, DEFAULT_COLLAPSED);

  toggleVisibility = (component: DashboardComponent) => {
    this.componentVisibility = {
      ...this.componentVisibility,
      [component]: !this.componentVisibility[component],
    };
    saveState(VISIBILITY_KEY, this.componentVisibility);
  };

  toggleCollapse = (component: DashboardComponent) => {
    this.componentCollapsed = {
      ...this.componentCollapsed,
      [component]: !this.componentCollapsed[component],
    };
    saveState(COLLAPSED_KEY, this.componentCollapsed);
  };
}
