/**
 * Due This Week Widget
 * Shows rentals due in the next 7 days
 */
import Component from '@glimmer/component';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { eq, gt } from 'ember-truth-helpers';
import { t } from 'ember-intl';
import { Badge } from '@/components/ui/badge';
import { itemsSummary } from '@/lib/dashboard/queries';
import { UnreturnedRentals } from '@/lib/dashboard/unreturned-rentals';
import { getRentalsDueInDays } from '@/lib/utils/dashboard-metrics';
import { formatDate } from '@/lib/utils/formatting';
import type { RentalExpanded } from '@/types';
import Calendar from '~icons/lucide/calendar';

export interface DueThisWeekSectionSignature {
	Args: {
		/** Opens the rental in the rental sheet */
		onOpenRental: (rental: RentalExpanded) => void;
	};
}

export class DueThisWeekSection extends Component<DueThisWeekSectionSignature> {
	unreturned = new UnreturnedRentals(this);

	get dueItems() {
		return getRentalsDueInDays(this.unreturned.rentals, 7);
	}

	get displayedItems() {
		return this.dueItems.slice(0, 10).map((item) => ({
			...item,
			itemsText: itemsSummary(
				item.rental.expand?.items?.[0],
				item.itemCount,
			),
		}));
	}

	get moreCount() {
		return this.dueItems.length - 10;
	}

	<template>
		{{#if this.unreturned.loading}}
			<p class="text-sm text-muted-foreground">{{t
					"dashboard.loading"
				}}</p>
		{{else if (eq this.dueItems.length 0)}}
			<div
				class="flex flex-col items-center justify-center py-8 text-center"
			>
				<Calendar
					class="h-12 w-12 text-muted-foreground/50 mb-3"
				/>
				<p
					class="text-sm font-medium text-muted-foreground"
				>
					{{t "dashboard.due.empty"}}
				</p>
				<p class="text-xs text-muted-foreground mt-1">
					{{t "dashboard.due.empty-hint"}}
				</p>
			</div>
		{{else}}
			<div class="space-y-2">
				<div
					class="space-y-2 max-h-[400px] overflow-y-auto pr-1"
				>
					{{#each
						this.displayedItems
						key="rental.id"
						as |item|
					}}
						<button
							type="button"
							class="block w-full text-left"
							{{on
								"click"
								(fn
									@onOpenRental
									item.rental
								)
							}}
						>
							<div
								class="p-3 rounded border bg-card hover:bg-muted/50 transition-colors"
							>
								<div
									class="flex items-start justify-between gap-2 mb-2"
								>
									<div
										class="font-medium text-sm truncate"
									>
										{{item.customerName}}
									</div>
									{{#if
										(eq
											item.daysUntilDue
											0
										)
									}}
										<Badge
											@variant="destructive"
											@class="text-xs"
										>
											{{t
												"dashboard.due.today"
											}}
										</Badge>
									{{else if
										(eq
											item.daysUntilDue
											1
										)
									}}
										<Badge
											@class="bg-yellow-500 hover:bg-yellow-600 text-xs"
										>
											{{t
												"dashboard.due.tomorrow"
											}}
										</Badge>
									{{else}}
										<Badge
											@variant="secondary"
											@class="text-xs"
										>
											{{t
												"dashboard.due.days"
												count=item.daysUntilDue
											}}
										</Badge>
									{{/if}}
								</div>
								<div
									class="text-xs text-muted-foreground truncate"
								>
									{{item.itemsText}}
								</div>
								<div
									class="text-xs text-muted-foreground mt-1"
								>
									{{t
										"dashboard.due.due"
									}}
									{{formatDate
										item.dueDate
									}}
								</div>
							</div>
						</button>
					{{/each}}
				</div>

				{{#if (gt this.moreCount 0)}}
					<p
						class="text-xs text-center text-muted-foreground pt-2 border-t"
					>
						{{t
							"dashboard.due.more"
							count=this.moreCount
						}}
					</p>
				{{/if}}
			</div>
		{{/if}}
	</template>
}
