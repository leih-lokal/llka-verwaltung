/**
 * Popover showing booking details with delete and convert-to-rental actions
 */

import { isDestroyed, isDestroying } from '@ember/destroyable';
import { on } from '@ember/modifier';
import { t } from 'ember-intl';
import { translate } from '@/lib/i18n';
import { formatDate } from '@/lib/utils/formatting';
import { service } from '@ember/service';
import { htmlSafe } from '@ember/template';
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { modifier } from 'ember-modifier';

import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { FormattedId } from '@/components/ui/formatted-id';
import {
	Popover,
	PopoverContent,
	PopoverTrigger,
} from '@/components/ui/popover';
import { Separator } from '@/components/ui/separator';
import {
	BOOKING_STATUS_COLORS,
	BOOKING_STATUS_LABELS,
	BOOKING_STATUS_TEXT_COLORS,
} from '@/lib/constants/statuses';
import { buildBookingSiblingFilter } from '@/lib/filters/filter-utils';
import { collections } from '@/lib/pocketbase/client';
import { BookingStatus } from '@/types';

import type ToastService from '@/services/toast';
import type { Booking, BookingExpanded } from '@/types';

import ArrowRightIcon from '~icons/lucide/arrow-right';
import EyeIcon from '~icons/lucide/eye';
import Trash2Icon from '~icons/lucide/trash-2';

interface BookingDetailPopoverSignature {
	Args: {
		booking: BookingExpanded | null;
		open: boolean;
		onOpenChange: (open: boolean) => void;
		/** Viewport coordinates */
		anchorPosition: { x: number; y: number } | null;
		onChanged?: () => void;
		onConvertToRental?: (booking: BookingExpanded) => void;
	};
}

/** Date-only field ("2026-12-14 00:00:00.000Z") in the UI locale */
function formatDay(dateStr: string): string {
	const d = dateStr.split(' ')[0] || dateStr.split('T')[0];
	const [y, m, day] = d.split('-').map(Number);
	return formatDate(new Date(y, m - 1, day));
}

const focusOnInsert = modifier((element: HTMLElement) => element.focus());

class BookingDetailPopover extends Component<BookingDetailPopoverSignature> {
	@service declare toast: ToastService;

	@tracked isDeleting = false;

	get anchorStyle() {
		const { x = 0, y = 0 } = this.args.anchorPosition ?? {};
		return htmlSafe(`left: ${x}px; top: ${y}px`);
	}

	get status() {
		return this.args.booking!.status;
	}

	get statusLabel() {
		return BOOKING_STATUS_LABELS[this.status];
	}

	get badgeStyle() {
		return htmlSafe(
			`background-color: ${BOOKING_STATUS_COLORS[this.status]}; color: ${BOOKING_STATUS_TEXT_COLORS[this.status]}`,
		);
	}

	get isReserved() {
		return this.status === BookingStatus.Reserved;
	}

	get itemName() {
		return (
			this.args.booking!.expand?.item?.name ||
			translate('bookings.popover.unknown-item')
		);
	}

	get itemIid() {
		return this.args.booking!.expand?.item?.iid;
	}

	get hasItemIid() {
		return this.itemIid != null;
	}

	get customerIid() {
		return this.args.booking!.expand?.customer?.iid;
	}

	get hasCustomerIid() {
		return this.customerIid != null;
	}

	get dateRange() {
		const { start_date, end_date } = this.args.booking!;
		return `${formatDay(start_date)} — ${formatDay(end_date)}`;
	}

	handleDelete = async () => {
		const booking = this.args.booking!;
		const gone = () => isDestroying(this) || isDestroyed(this);
		this.isDeleting = true;
		try {
			// All sibling records (same item + customer + dates = one logical group)
			const siblings = await collections
				.bookings()
				.getFullList<Booking>({
					filter: buildBookingSiblingFilter(
						booking,
					),
				});
			await Promise.all(
				siblings.map((s) =>
					collections.bookings().delete(s.id),
				),
			);
			if (gone()) return;
			this.toast.success(
				translate('bookings.popover.deleted', {
					count: siblings.length,
				}),
			);
			this.args.onChanged?.();
			this.args.onOpenChange(false);
		} catch (err) {
			console.error('Error deleting booking:', err);
			if (!gone())
				this.toast.error(
					translate(
						'bookings.popover.delete-error',
					),
				);
		} finally {
			if (!gone()) this.isDeleting = false;
		}
	};

	handleConvert = () => {
		this.args.onConvertToRental?.(this.args.booking!);
		this.args.onOpenChange(false);
	};

	closeOnEscape = (event: KeyboardEvent) => {
		if (event.key === 'Escape') this.args.onOpenChange(false);
	};

	<template>
		{{#if @booking}}
			<Popover
				@open={{@open}}
				@onOpenChange={{@onOpenChange}}
			>
				{{! PopoverAnchor does not register its element; the content is positioned against the trigger element }}
				<PopoverTrigger @asChild={{true}} as |anchor|>
					<div
						class="fixed pointer-events-none w-0 h-0"
						style={{this.anchorStyle}}
						{{anchor.modifiers}}
					></div>
				</PopoverTrigger>
				<PopoverContent
					@class="w-72 p-0"
					@side="right"
					@align="start"
					@sideOffset={{8}}
					tabindex="-1"
					{{focusOnInsert}}
					{{on "keydown" this.closeOnEscape}}
				>
					<div class="p-3 space-y-3">
						<div
							class="flex items-center justify-between gap-2"
						>
							<div
								class="font-semibold text-sm truncate"
							>
								{{#if
									this.hasCustomerIid
								}}
									<span
										class="text-muted-foreground mr-1"
									>#{{this.customerIid}}</span>
								{{else}}
									<span
										class="mr-1"
									>★</span>
								{{/if}}
								{{@booking.customer_name}}
							</div>
							<Badge
								@class="shrink-0 text-[10px] px-1.5 py-0"
								style={{this.badgeStyle}}
							>
								{{this.statusLabel}}
							</Badge>
						</div>

						<div
							class="text-xs space-y-1 text-muted-foreground"
						>
							<div
								class="flex items-center gap-1.5"
							>
								{{#if
									this.hasItemIid
								}}
									<FormattedId
										@id={{this.itemIid}}
										@size="sm"
									/>
								{{/if}}
								<span
								>{{this.itemName}}</span>
							</div>
							<div>
								{{this.dateRange}}
							</div>
							{{#if
								@booking.customer_phone
							}}
								<div
								>{{@booking.customer_phone}}</div>
							{{/if}}
							{{#if @booking.notes}}
								<div
									class="italic"
								>{{@booking.notes}}</div>
							{{/if}}
						</div>

						<Separator />

						<div class="flex gap-2">
							<Button
								@variant="destructive"
								@size="sm"
								@class="flex-1 h-7 text-xs"
								@disabled={{this.isDeleting}}
								{{on
									"click"
									this.handleDelete
								}}
							>
								<Trash2Icon
									class="h-3 w-3 mr-1"
								/>
								{{t
									"common.delete"
								}}
							</Button>
							{{#if
								@booking.associated_rental
							}}
								<Button
									@variant="outline"
									@size="sm"
									@class="flex-1 h-7 text-xs"
									{{on
										"click"
										this.handleConvert
									}}
								>
									<EyeIcon
										class="h-3 w-3 mr-1"
									/>
									{{t
										"bookings.popover.show-rental"
									}}
								</Button>
							{{else if
								this.isReserved
							}}
								<Button
									@variant="default"
									@size="sm"
									@class="flex-1 h-7 text-xs"
									{{on
										"click"
										this.handleConvert
									}}
								>
									<ArrowRightIcon
										class="h-3 w-3 mr-1"
									/>
									{{t
										"bookings.popover.to-rental"
									}}
								</Button>
							{{/if}}
						</div>
					</div>
				</PopoverContent>
			</Popover>
		{{/if}}
	</template>
}

export { BookingDetailPopover };
