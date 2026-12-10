/**
 * Filter chip component for displaying active filters inline
 */

import Component from '@glimmer/component';
import { on } from '@ember/modifier';
import { t } from 'ember-intl';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import X from '~icons/lucide/x';

type ChipType =
	| 'status'
	| 'date'
	| 'category'
	| 'numeric'
	| 'boolean'
	| 'text'
	| 'default';

export interface FilterChipSignature {
	Args: {
		/** Filter label to display */
		label: string;
		/** Filter type for styling */
		type?: ChipType;
		onRemove: () => void;
	};
}

const chipVariants = {
	status: 'default',
	date: 'secondary',
	category: 'outline',
	numeric: 'outline',
	boolean: 'default',
	text: 'secondary',
	default: 'secondary',
} as const;

export class FilterChip extends Component<FilterChipSignature> {
	get variant() {
		return chipVariants[this.args.type ?? 'default'];
	}

	remove = (event: Event) => {
		event.stopPropagation();
		this.args.onRemove();
	};

	<template>
		<Badge
			@variant={{this.variant}}
			@class="pl-2 pr-1 py-1 gap-1 text-xs"
		>
			<span>{{@label}}</span>
			<Button
				@variant="ghost"
				@size="sm"
				@class="h-3 w-3 p-0 hover:bg-transparent"
				{{on "click" this.remove}}
			>
				<X class="h-3 w-3" />
				<span class="sr-only">{{t
						"filters.chip.remove"
					}}</span>
			</Button>
		</Badge>
	</template>
}
