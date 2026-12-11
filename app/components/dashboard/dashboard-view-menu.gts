/**
 * Dashboard View Menu
 * Dropdown menu for toggling visibility of dashboard components
 */
import Component from '@glimmer/component';
import { service } from '@ember/service';
import { fn, get } from '@ember/helper';
import type { ComponentLike } from '@glint/template';
import { t } from 'ember-intl';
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
import { translate } from '@/lib/i18n';
import type SettingsService from '@/services/settings';
import AlertCircle from '~icons/lucide/circle-alert';
import BarChart3 from '~icons/lucide/chart-column';
import Calendar from '~icons/lucide/calendar';
import ClipboardList from '~icons/lucide/clipboard-list';
import Eye from '~icons/lucide/eye';
import StickyNote from '~icons/lucide/sticky-note';

type Icon = ComponentLike<{ Element: SVGElement }>;

// the section titles of the dashboard, keyed by component
const sectionTitle = (component: DashboardComponent) =>
	translate(`dashboard.section.${component}`);

const COMPONENTS: {
	component: DashboardComponent;
	icon: Icon;
}[] = [
	{
		component: 'overdue-alert',

		icon: AlertCircle,
	},
	{
		component: 'due-this-week',

		icon: Calendar,
	},
	{
		component: 'today-activity',

		icon: BarChart3,
	},
	{
		component: 'todays-reservations',

		icon: Calendar,
	},
	{
		component: 'active-rentals',

		icon: ClipboardList,
	},
	{ component: 'dashboard-notes', icon: StickyNote },
	{ component: 'stats-chart', icon: BarChart3 },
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
		return COMPONENTS.filter(
			(entry) =>
				entry.component !== 'todays-reservations' ||
				this.settings.reservations_enabled,
		);
	}

	<template>
		<DropdownMenu>
			<DropdownMenuTrigger @asChild={{true}} as |trigger|>
				<Button
					@variant="outline"
					@size="sm"
					{{trigger.modifiers}}
				>
					<Eye class="mr-2 h-4 w-4" />
					{{t "dashboard.view.button"}}
				</Button>
			</DropdownMenuTrigger>
			<DropdownMenuContent @align="end" @class="w-56">
				<DropdownMenuLabel>{{t
						"dashboard.view.label"
					}}</DropdownMenuLabel>
				<DropdownMenuSeparator />
				{{#each
					this.entries key="component"
					as |entry|
				}}
					<DropdownMenuCheckboxItem
						@checked={{get
							@visibility
							entry.component
						}}
						@onCheckedChange={{fn
							@onToggleVisibility
							entry.component
						}}
					>
						<entry.icon
							class="mr-2 h-4 w-4"
						/>
						{{sectionTitle entry.component}}
					</DropdownMenuCheckboxItem>
				{{/each}}
			</DropdownMenuContent>
		</DropdownMenu>
	</template>
}
