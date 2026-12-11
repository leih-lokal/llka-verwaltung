/**
 * Today's reservations section with complete-to-rental functionality
 */
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { service } from '@ember/service';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { eq } from 'ember-truth-helpers';
import { t } from 'ember-intl';
import { endOfDay, parseISO, startOfDay } from 'date-fns';
import type Owner from '@ember/owner';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { itemsSummary } from '@/lib/dashboard/queries';
import { translate } from '@/lib/i18n';
import { collections, pb } from '@/lib/pocketbase/client';
import { subscribeRealtime } from '@/lib/pocketbase/realtime-subscription';
import type ToastService from '@/services/toast';
import type { Reservation, ReservationExpanded } from '@/types';
import ArrowsUpFromLine from '~icons/lucide/arrows-up-from-line';
import CheckCircle2 from '~icons/lucide/circle-check';
import ExternalLink from '~icons/lucide/external-link';

const itemsText = (reservation: ReservationExpanded) =>
	itemsSummary(
		reservation.expand?.items?.[0],
		reservation.items?.length || 0,
	);

const byCustomerName = (a: ReservationExpanded, b: ReservationExpanded) =>
	a.customer_name.localeCompare(b.customer_name);

/** Open reservation with pickup today */
function isForToday(reservation: Reservation): boolean {
	const today = new Date();
	const pickupDate = parseISO(reservation.pickup);
	return (
		!reservation.done &&
		pickupDate >= startOfDay(today) &&
		pickupDate <= endOfDay(today)
	);
}

export interface TodaysReservationsSectionSignature {
	Args: {
		/** Opens the rental sheet prefilled from the reservation */
		onCompleteReservation: (
			reservation: ReservationExpanded,
		) => void;
		/** Opens the reservation in the reservation sheet */
		onOpenReservation: (reservation: ReservationExpanded) => void;
		onReservationCompleted?: () => void;
	};
}

export class TodaysReservationsSection extends Component<TodaysReservationsSectionSignature> {
	@service declare toast: ToastService;

	@tracked reservations: ReservationExpanded[] = [];
	@tracked loading = true;
	@tracked completingId: string | null = null;

	constructor(
		owner: Owner,
		args: TodaysReservationsSectionSignature['Args'],
	) {
		super(owner, args);
		void this.loadReservations();

		subscribeRealtime<Reservation>(this, 'reservation', {
			onCreated: async (reservation) => {
				if (!isForToday(reservation)) return;
				const expanded = await this.fetchExpanded(
					reservation.id,
				);
				if (
					!expanded ||
					this.reservations.some(
						(r) => r.id === expanded.id,
					)
				)
					return;
				this.reservations = [
					...this.reservations,
					expanded,
				].sort(byCustomerName);
			},
			onUpdated: async (reservation) => {
				if (isForToday(reservation)) {
					const expanded =
						await this.fetchExpanded(
							reservation.id,
						);
					if (!expanded) return;
					this.reservations = this.reservations
						.map((r) =>
							r.id === expanded.id
								? expanded
								: r,
						)
						.sort(byCustomerName);
				} else {
					this.remove(reservation.id);
				}
			},
			onDeleted: (reservation) => this.remove(reservation.id),
			onResubscribe: () => this.loadReservations(),
		});
	}

	private get gone() {
		return isDestroying(this) || isDestroyed(this);
	}

	private remove(id: string) {
		this.reservations = this.reservations.filter(
			(r) => r.id !== id,
		);
	}

	/** Undefined when the request failed or the component is gone */
	private async fetchExpanded(id: string) {
		try {
			const expanded = await collections
				.reservations()
				.getOne<ReservationExpanded>(id, {
					expand: 'items',
				});
			return this.gone ? undefined : expanded;
		} catch (err) {
			console.error(
				'Error fetching expanded reservation:',
				err,
			);
			return undefined;
		}
	}

	loadReservations = async () => {
		try {
			this.loading = true;

			const today = new Date();
			const start: Date = startOfDay(today);
			const end: Date = endOfDay(today);
			const result = await collections
				.reservations()
				.getFullList<ReservationExpanded>({
					expand: 'items',
					filter: pb.filter(
						'done = false && pickup >= {:start} && pickup <= {:end}',
						{ start, end },
					),
					sort: 'customer_name',
				});
			if (this.gone) return;

			this.reservations = result;
		} catch (error) {
			if (this.gone) return;
			console.error('Failed to load reservations:', error);
			this.toast.error(
				translate('dashboard.reservations.load-error'),
			);
		} finally {
			if (!this.gone) this.loading = false;
		}
	};

	handleMarkAsDone = async (reservationId: string) => {
		if (!confirm(translate('dashboard.reservations.confirm-done')))
			return;

		try {
			this.completingId = reservationId;
			await collections
				.reservations()
				.update(reservationId, { done: true });
			if (this.gone) return;
			this.toast.success(
				translate('dashboard.reservations.done'),
			);
			void this.loadReservations();
			this.args.onReservationCompleted?.();
		} catch (error) {
			if (this.gone) return;
			console.error(
				'Failed to mark reservation as done:',
				error,
			);
			this.toast.error(
				translate('dashboard.reservations.done-error'),
			);
		} finally {
			if (!this.gone) this.completingId = null;
		}
	};

	<template>
		{{#if this.loading}}
			<p class="text-sm text-muted-foreground">{{t
					"dashboard.loading"
				}}</p>
		{{else if (eq this.reservations.length 0)}}
			<p class="text-sm text-muted-foreground">
				{{t "dashboard.reservations.empty"}}
			</p>
		{{else}}
			<div class="space-y-2">
				{{#each
					this.reservations key="id"
					as |reservation|
				}}
					<div
						class="flex items-center gap-3 p-2.5 rounded border bg-muted/30 hover:bg-muted/50 transition-colors text-sm"
					>
						<div
							class="flex items-center gap-1.5 min-w-[160px]"
						>
							<span
								class="font-medium truncate"
							>
								{{reservation.customer_name}}
							</span>
							{{#if
								reservation.is_new_customer
							}}
								<Badge
									@class="text-[10px] px-1.5 py-0.5"
								>{{t
										"common.new"
									}}</Badge>
							{{/if}}
						</div>

						{{#if reservation.otp}}
							<div
								class="bg-red-100 border border-red-300 rounded px-2.5 py-1"
							>
								<span
									class="font-mono font-bold text-red-600 tracking-wide"
								>
									{{reservation.otp}}
								</span>
							</div>
						{{/if}}

						<div
							class="flex-1 min-w-0 truncate text-muted-foreground"
						>
							{{itemsText
								reservation
							}}
						</div>

						<div
							class="flex items-center gap-1"
						>
							<Button
								@size="sm"
								@variant="default"
								@class="h-8 w-8 p-0"
								title={{t
									"reservations.list.convert"
								}}
								disabled={{eq
									this.completingId
									reservation.id
								}}
								{{on
									"click"
									(fn
										@onCompleteReservation
										reservation
									)
								}}
							>
								<ArrowsUpFromLine
									class="h-4 w-4"
								/>
							</Button>
							<Button
								@size="sm"
								@variant="ghost"
								@class="h-8 w-8 p-0"
								title={{t
									"dashboard.reservations.mark-done"
								}}
								disabled={{eq
									this.completingId
									reservation.id
								}}
								{{on
									"click"
									(fn
										this.handleMarkAsDone
										reservation.id
									)
								}}
							>
								<CheckCircle2
									class="h-4 w-4"
								/>
							</Button>
							<Button
								@size="sm"
								@variant="ghost"
								@class="h-8 w-8 p-0"
								title={{t
									"dashboard.reservations.details"
								}}
								{{on
									"click"
									(fn
										@onOpenReservation
										reservation
									)
								}}
							>
								<ExternalLink
									class="h-4 w-4"
								/>
							</Button>
						</div>

						{{#if reservation.comments}}
							<div
								class="text-muted-foreground"
								title={{reservation.comments}}
							>
								💬
							</div>
						{{/if}}
					</div>
				{{/each}}
			</div>
		{{/if}}
	</template>
}
