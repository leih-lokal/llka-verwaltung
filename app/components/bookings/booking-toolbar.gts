/**
 * Booking grid toolbar with month navigation and stats
 */

import { on } from '@ember/modifier';
import { t } from 'ember-intl';
import { formatDate } from '@/lib/utils/formatting';
import Component from '@glimmer/component';

import { Button } from '@/components/ui/button';
import { BookingStatus } from '@/types';

import type { BookingSlot } from '@/lib/utils/booking-grid';

import ChevronLeft from '~icons/lucide/chevron-left';
import ChevronRight from '~icons/lucide/chevron-right';
import PlusIcon from '~icons/lucide/plus';

interface BookingToolbarSignature {
	Args: {
		year: number;
		/** 0-indexed */
		month: number;
		bookingSlots: BookingSlot[];
		onPrevMonth: () => void;
		onNextMonth: () => void;
		onToday: () => void;
		onCreateNew: () => void;
	};
}

class BookingToolbar extends Component<BookingToolbarSignature> {
	get monthName() {
		return formatDate(
			new Date(this.args.year, this.args.month, 1),
			'LLLL',
		);
	}

	get stats() {
		let reserved = 0;
		let active = 0;
		let overdue = 0;
		let returned = 0;
		const customers = new Set<string>();

		for (const slot of this.args.bookingSlots) {
			const s = slot.booking.status;
			if (s === BookingStatus.Reserved) reserved++;
			else if (s === BookingStatus.Active) active++;
			else if (s === BookingStatus.Overdue) overdue++;
			else if (s === BookingStatus.Returned) returned++;
			customers.add(slot.booking.customer_name);
		}

		return {
			total: this.args.bookingSlots.length,
			reserved,
			active,
			overdue,
			returned,
			customers: customers.size,
		};
	}

	<template>
		<div
			class="border-b-2 border-primary bg-background p-4 flex items-center gap-2"
		>
			<Button
				@size="sm"
				@class="h-10"
				{{on "click" @onCreateNew}}
			>
				<PlusIcon class="size-4 mr-2" />
				{{t "common.new"}}
			</Button>
			<Button
				@variant="outline"
				@size="icon"
				aria-label={{t "bookings.toolbar.prev-month"}}
				{{on "click" @onPrevMonth}}
			>
				<ChevronLeft class="h-4 w-4" />
			</Button>
			<Button
				@variant="outline"
				@size="icon"
				aria-label={{t "bookings.toolbar.next-month"}}
				{{on "click" @onNextMonth}}
			>
				<ChevronRight class="h-4 w-4" />
			</Button>
			<Button
				@variant="outline"
				@size="sm"
				{{on "click" @onToday}}
			>
				{{t "bookings.toolbar.today"}}
			</Button>
			<h2 class="text-lg font-semibold ml-2">
				{{this.monthName}}
				{{@year}}
			</h2>

			{{#if this.stats.total}}
				<div
					class="ml-auto flex items-center gap-3 text-xs text-muted-foreground"
				>
					<span>
						<span
							class="font-semibold text-foreground"
						>{{this.stats.total}}</span>
						{{t
							"bookings.toolbar.bookings"
						}}
					</span>
					<span class="text-border">|</span>
					<span>
						<span
							class="font-semibold text-foreground"
						>{{this.stats.customers}}</span>
						{{t
							"bookings.toolbar.customers"
						}}
					</span>
					{{#if this.stats.reserved}}
						<span
							class="text-border"
						>|</span>
						<span>
							<span
								class="font-semibold"
								style="color: hsl(210 70% 40%)"
							>{{this.stats.reserved}}</span>
							{{t
								"bookings.toolbar.reserved"
							}}
						</span>
					{{/if}}
					{{#if this.stats.active}}
						<span
							class="text-border"
						>|</span>
						<span>
							<span
								class="font-semibold"
								style="color: hsl(120 50% 35%)"
							>{{this.stats.active}}</span>
							{{t
								"bookings.toolbar.active"
							}}
						</span>
					{{/if}}
					{{#if this.stats.overdue}}
						<span
							class="text-border"
						>|</span>
						<span>
							<span
								class="font-semibold"
								style="color: hsl(0 70% 40%)"
							>{{this.stats.overdue}}</span>
							{{t
								"bookings.toolbar.overdue"
							}}
						</span>
					{{/if}}
					{{#if this.stats.returned}}
						<span
							class="text-border"
						>|</span>
						<span>
							<span
								class="font-semibold text-muted-foreground"
							>{{this.stats.returned}}</span>
							{{t
								"bookings.toolbar.returned"
							}}
						</span>
					{{/if}}
				</div>
			{{/if}}
		</div>
	</template>
}

export { BookingToolbar };
