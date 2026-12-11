/**
 * Collapsible Section Wrapper
 * Reusable wrapper that adds collapse functionality to dashboard sections
 */
import Component from '@glimmer/component';
import { guidFor } from '@ember/object/internals';
import { on } from '@ember/modifier';
import { t } from 'ember-intl';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { translate } from '@/lib/i18n';
import { cn } from '@/lib/utils';
import ChevronDown from '~icons/lucide/chevron-down';
import ChevronUp from '~icons/lucide/chevron-up';

export interface CollapsibleSectionSignature {
	Args: {
		title: string;
		isCollapsed: boolean;
		onToggleCollapse: () => void;
		class?: string;
	};
	Blocks: {
		titleIcon: [];
		headerActions: [];
		default: [];
	};
}

export class CollapsibleSection extends Component<CollapsibleSectionSignature> {
	contentId = `${guidFor(this)}-content`;

	get toggleLabel() {
		return translate(
			this.args.isCollapsed
				? 'dashboard.expand-label'
				: 'dashboard.collapse-label',
			{ title: this.args.title },
		);
	}

	<template>
		<Card @class={{@class}}>
			<CardHeader>
				<div class="flex items-center justify-between">
					<CardTitle
						@class="flex items-center gap-2"
					>
						{{yield to="titleIcon"}}
						<span>{{@title}}</span>
					</CardTitle>
					<div class="flex items-center gap-2">
						{{yield to="headerActions"}}
						<Button
							@size="sm"
							@variant="ghost"
							@class="h-8 w-8 p-0"
							title={{if
								@isCollapsed
								(t
									"dashboard.expand"
								)
								(t
									"dashboard.collapse"
								)
							}}
							aria-label={{this.toggleLabel}}
							aria-expanded={{if
								@isCollapsed
								"false"
								"true"
							}}
							aria-controls={{this.contentId}}
							{{on
								"click"
								@onToggleCollapse
							}}
						>
							{{#if @isCollapsed}}
								<ChevronDown
									class="h-4 w-4"
								/>
							{{else}}
								<ChevronUp
									class="h-4 w-4"
								/>
							{{/if}}
						</Button>
					</div>
				</div>
			</CardHeader>
			{{! inert keeps collapsed content out of the tab order while max-h-0 animates }}
			<div
				id={{this.contentId}}
				inert={{@isCollapsed}}
				class={{cn
					"transition-all duration-200 ease-in-out overflow-hidden"
					(if
						@isCollapsed
						"max-h-0"
						"max-h-[5000px]"
					)
				}}
			>
				<CardContent>{{yield}}</CardContent>
			</div>
		</Card>
	</template>
}
