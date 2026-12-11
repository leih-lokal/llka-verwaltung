import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { t } from 'ember-intl';
import type Owner from '@ember/owner';
import type RouterService from '@ember/routing/router-service';
import { service } from '@ember/service';
import config from 'llka-verwaltung/config/environment';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { collections, pb } from '@/lib/pocketbase/client';
import { subscribeRealtime } from '@/lib/pocketbase/realtime-subscription';
import { formatDateTime } from '@/lib/utils/formatting';
import type { Reservation, ReservationExpanded } from '@/types';
import Clock from '~icons/lucide/clock';
import MapPin from '~icons/lucide/map-pin';
import Package from '~icons/lucide/package';
import User from '~icons/lucide/user';
import X from '~icons/lucide/x';

const AUTO_DISMISS_MS = 30000;

const paddedIid = (iid: number) => String(iid).padStart(4, '0');

/**
 * Large notification when an on-premises (terminal) reservation is created or
 * updated (components/notifications/on-premises-notification.tsx).
 */
export default class OnPremisesNotification extends Component {
	@service declare router: RouterService;

	@tracked notifications: ReservationExpanded[] = [];

	private audio = new Audio(`${config.rootURL}alert_simple.mp3`);
	// `updated` of the last notification per reservation, so a catch-up doesn't repeat it
	private notified = new Map<string, string>();
	private seenUntil: Date | null = new Date();

	constructor(owner: Owner, args: object) {
		super(owner, args);
		this.audio.load();

		const onChange = async (reservation: Reservation) => {
			this.seenUntil = new Date();
			if (reservation.on_premises)
				await this.showNotification(reservation);
		};
		subscribeRealtime<Reservation>(this, 'reservation', {
			onCreated: onChange,
			onUpdated: onChange,
			// terminal pickups announced while paused or disconnected
			onResubscribe: this.catchUp,
		});
	}

	private get gone() {
		return isDestroying(this) || isDestroyed(this);
	}

	private addNotification(reservation: ReservationExpanded) {
		this.notified.set(reservation.id, reservation.updated);
		this.notifications = [
			reservation,
			...this.notifications.filter(
				(each) => each.id !== reservation.id,
			),
		];
		this.audio.currentTime = 0;
		this.audio.play().catch((err) => {
			console.error(
				'Failed to play notification sound:',
				err,
			);
		});
		setTimeout(() => this.dismiss(reservation.id), AUTO_DISMISS_MS);
	}

	private async showNotification(reservation: Reservation) {
		try {
			const expanded = await collections
				.reservations()
				.getOne<ReservationExpanded>(reservation.id, {
					expand: 'items',
				});
			if (this.gone) return;
			this.addNotification(expanded);
		} catch (err) {
			console.error(
				'Error fetching reservation details:',
				err,
			);
		}
	}

	dismiss = (id: string) => {
		if (this.gone) return;
		this.notifications = this.notifications.filter(
			(each) => each.id !== id,
		);
	};

	// open on-premises reservations changed during the gap, at most the 10 latest
	private catchUp = async () => {
		const since = this.seenUntil;
		this.seenUntil = new Date();
		if (!since) return;

		const { items } = await collections
			.reservations()
			.getList<ReservationExpanded>(1, 10, {
				filter: pb.filter(
					'on_premises = true && done = false && updated >= {:since}',
					{ since },
				),
				expand: 'items',
				sort: 'updated',
				skipTotal: true,
			});
		if (this.gone) return;
		for (const reservation of items) {
			if (
				this.notified.get(reservation.id) !==
				reservation.updated
			)
				this.addNotification(reservation);
		}
	};

	showDetails = (id: string) =>
		void this.router.transitionTo(`/reservations?view=${id}`);

	<template>
		{{#if this.notifications.length}}
			<div
				class="fixed top-20 right-4 z-50 space-y-3 w-full max-w-md pointer-events-none"
			>
				{{#each
					this.notifications key="id"
					as |notification|
				}}
					<div
						role="alert"
						class="pointer-events-auto focus-ring-light bg-linear-to-tl from-red-800 to-red-700 text-white rounded-lg shadow-2xl border-2 border-white animate-in slide-in-from-right-5 duration-300"
					>
						<div class="p-5">
							<div
								class="flex items-start justify-between mb-3"
							>
								<div
									class="flex items-center gap-2"
								>
									<div
										class="bg-white/20 p-2 rounded-full"
									>
										<MapPin
											class="h-6 w-6"
										/>
									</div>
									<div>
										<h3
											class="font-bold text-lg"
										>{{t
												"on-premises.title"
											}}</h3>
										<p
											class="text-sm text-white/90"
										>{{t
												"on-premises.subtitle"
											}}</p>
									</div>
								</div>
								<Button
									@variant="ghost"
									@size="sm"
									@class="h-8 w-8 p-0 text-white hover:bg-white/20 -mt-1 -mr-1"
									aria-label={{t
										"on-premises.dismiss"
									}}
									{{on
										"click"
										(fn
											this.dismiss
											notification.id
										)
									}}
								>
									<X
										class="h-5 w-5"
										aria-hidden="true"
									/>
								</Button>
							</div>

							{{#if notification.otp}}
								<div
									class="bg-white rounded-lg p-4 mb-3"
								>
									<div
										class="text-center"
									>
										<p
											class="text-xs font-medium text-gray-600 mb-1"
										>{{t
												"on-premises.otp"
											}}</p>
										<p
											class="text-4xl font-bold font-mono tracking-widest text-gray-900"
										>
											{{notification.otp}}
										</p>
									</div>
								</div>
							{{/if}}

							<div
								class="space-y-2 mb-3 bg-white/10 rounded-lg p-3"
							>
								<div
									class="flex items-center gap-2"
								>
									<User
										class="h-4 w-4 flex-shrink-0"
									/>
									<div
										class="flex-1"
									>
										<p
											class="font-semibold"
										>{{notification.customer_name}}</p>
										{{#if
											notification.customer_phone
										}}
											<p
												class="text-sm text-white/90"
											>{{notification.customer_phone}}</p>
										{{/if}}
									</div>
									{{#if
										notification.is_new_customer
									}}
										<Badge
											@class="bg-yellow-400 text-yellow-900 border-0"
										>
											{{t
												"on-premises.new-customer"
											}}
										</Badge>
									{{/if}}
								</div>

								<div
									class="flex items-center gap-2 text-sm text-white/90"
								>
									<Clock
										class="h-4 w-4 flex-shrink-0"
									/>
									<span
									>{{t
											"on-premises.pickup"
										}}
										{{formatDateTime
											notification.pickup
										}}</span>
								</div>
							</div>

							{{#if
								notification.expand.items.length
							}}
								<div
									class="bg-white/10 rounded-lg p-3"
								>
									<div
										class="flex items-center gap-2 mb-2"
									>
										<Package
											class="h-4 w-4"
										/>
										<p
											class="text-sm font-semibold"
										>
											{{t
												"on-premises.items"
												count=notification.expand.items.length
											}}
										</p>
									</div>
									<div
										class="space-y-1 max-h-32 overflow-y-auto"
									>
										{{#each
											notification.expand.items
											key="id"
											as |item|
										}}
											<div
												class="text-sm flex items-center gap-2 text-white/90"
											>
												<span
													class="font-mono font-semibold"
												>
													#{{paddedIid
														item.iid
													}}
												</span>
												<span
													class="truncate"
												>{{item.name}}</span>
											</div>
										{{/each}}
									</div>
								</div>
							{{/if}}

							{{#if
								notification.comments
							}}
								<div
									class="mt-3 bg-white/10 rounded-lg p-3"
								>
									<p
										class="text-sm italic text-white/90"
									>„{{notification.comments}}“</p>
								</div>
							{{/if}}

							<div class="mt-4">
								<Button
									@class="w-full bg-white text-red-700 hover:bg-white/90 font-semibold"
									{{on
										"click"
										(fn
											this.showDetails
											notification.id
										)
									}}
								>
									{{t
										"on-premises.details"
									}}
								</Button>
							</div>
						</div>
					</div>
				{{/each}}
			</div>
		{{/if}}
	</template>
}
