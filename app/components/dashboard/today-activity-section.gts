/**
 * Today's Activity Widget
 * Shows daily activity summary: checkouts, returns, new customers, reservations
 */
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { service } from '@ember/service';
import { addDays } from 'date-fns';
import { t } from 'ember-intl';
import type Owner from '@ember/owner';
import { translate } from '@/lib/i18n';
import { collections } from '@/lib/pocketbase/client';
import { subscribeRealtime } from '@/lib/pocketbase/realtime-subscription';
import { dateToLocalString } from '@/lib/utils/formatting';
import type SettingsService from '@/services/settings';
import type ToastService from '@/services/toast';
import type { Customer, Rental, Reservation } from '@/types';
import Calendar from '~icons/lucide/calendar';
import CheckCircle from '~icons/lucide/circle-check-big';
import Package from '~icons/lucide/package';
import Users from '~icons/lucide/users';

interface TodayCounts {
	checkouts: number;
	returns: number;
	newCustomers: number;
	newReservations: number;
}

export class TodayActivitySection extends Component {
	@service declare settings: SettingsService;
	@service declare toast: ToastService;

	@tracked loading = true;
	@tracked counts: TodayCounts = {
		checkouts: 0,
		returns: 0,
		newCustomers: 0,
		newReservations: 0,
	};

	constructor(owner: Owner, args: object) {
		super(owner, args);
		void this.loadCounts();

		// refresh the counts on any change
		const reload = () => this.loadCounts();
		subscribeRealtime<Rental>(this, 'rental', {
			onCreated: reload,
			onUpdated: reload,
			onDeleted: reload,
			// one reload covers all three collections: they pause and reconnect together
			onResubscribe: reload,
		});
		subscribeRealtime<Customer>(this, 'customer', {
			onCreated: reload,
			onUpdated: reload,
			onDeleted: reload,
		});
		subscribeRealtime<Reservation>(this, 'reservation', {
			onCreated: reload,
			onUpdated: reload,
			onDeleted: reload,
			enabled: this.settings.reservations_enabled,
		});
	}

	loadCounts = async () => {
		const reservationsEnabled = this.settings.reservations_enabled;
		try {
			this.loading = true;

			// rented_on / returned_on / registered_on are date-only: compare against
			// local date strings. `created` is a UTC datetime: compare against the
			// UTC range of the local day.
			const localMidnight = new Date();
			localMidnight.setHours(0, 0, 0, 0);
			const tomorrowMidnight = addDays(localMidnight, 1); // not +24h: DST days are 23h/25h
			const todayStr = dateToLocalString(localMidnight);
			const tomorrowStr = dateToLocalString(tomorrowMidnight);
			const createdStart = localMidnight
				.toISOString()
				.replace('T', ' ')
				.substring(0, 19);
			const createdEnd = tomorrowMidnight
				.toISOString()
				.replace('T', ' ')
				.substring(0, 19);

			const queries = [
				collections.rentals().getList(1, 1, {
					filter: `rented_on >= '${todayStr}' && rented_on < '${tomorrowStr}'`,
				}),
				collections.rentals().getList(1, 1, {
					filter: `returned_on >= '${todayStr}' && returned_on < '${tomorrowStr}'`,
				}),
				collections.customers().getList(1, 1, {
					filter: `registered_on >= '${todayStr}' && registered_on < '${tomorrowStr}'`,
				}),
			];

			if (reservationsEnabled) {
				queries.push(
					collections
						.reservations()
						.getList(1, 1, {
							filter: `created >= '${createdStart}' && created < '${createdEnd}'`,
						}),
				);
			}

			const results = await Promise.all(queries);
			if (isDestroying(this) || isDestroyed(this)) return;

			this.counts = {
				checkouts: results[0]?.totalItems ?? 0,
				returns: results[1]?.totalItems ?? 0,
				newCustomers: results[2]?.totalItems ?? 0,
				newReservations: results[3]?.totalItems ?? 0,
			};
		} catch (error) {
			if (isDestroying(this) || isDestroyed(this)) return;
			console.error('Failed to load counts:', error);
			this.toast.error(
				translate('dashboard.today.load-error'),
			);
		} finally {
			if (!(isDestroying(this) || isDestroyed(this)))
				this.loading = false;
		}
	};

	get hasNewCustomers() {
		return this.counts.newCustomers > 0;
	}

	<template>
		{{#if this.loading}}
			<p class="text-sm text-muted-foreground">{{t
					"dashboard.loading"
				}}</p>
		{{else}}
			<div class="grid grid-cols-2 gap-3">
				<div
					class="bg-blue-50 border border-blue-200 rounded-lg p-4"
				>
					<div
						class="flex items-center gap-2 mb-2"
					>
						<Package
							class="h-4 w-4 text-blue-600"
						/>
						<span
							class="text-xs font-medium text-blue-700"
						>{{t
								"dashboard.today.rentals"
							}}</span>
					</div>
					<div
						class="text-2xl font-bold text-blue-900"
					>
						{{this.counts.checkouts}}
					</div>
					<div
						class="text-xs text-blue-600 mt-1"
					>{{t
							"dashboard.today.rentals-hint"
						}}</div>
				</div>

				<div
					class="bg-green-50 border border-green-200 rounded-lg p-4"
				>
					<div
						class="flex items-center gap-2 mb-2"
					>
						<CheckCircle
							class="h-4 w-4 text-green-600"
						/>
						<span
							class="text-xs font-medium text-green-700"
						>{{t
								"dashboard.today.returns"
							}}</span>
					</div>
					<div
						class="text-2xl font-bold text-green-900"
					>
						{{this.counts.returns}}
					</div>
					<div
						class="text-xs text-green-600 mt-1"
					>{{t
							"dashboard.today.returns-hint"
						}}</div>
				</div>

				<div
					class="{{if
							this.hasNewCustomers
							'bg-purple-50 border-purple-200'
							'bg-gray-50 border-gray-200'
						}}
						border rounded-lg p-4"
				>
					<div
						class="flex items-center gap-2 mb-2"
					>
						<Users
							class="h-4 w-4
								{{if
									this.hasNewCustomers
									'text-purple-600'
									'text-gray-600'
								}}"
						/>
						<span
							class="text-xs font-medium
								{{if
									this.hasNewCustomers
									'text-purple-700'
									'text-gray-700'
								}}"
						>
							{{t
								"dashboard.today.customers"
							}}
						</span>
					</div>
					<div
						class="text-2xl font-bold
							{{if
								this.hasNewCustomers
								'text-purple-900'
								'text-gray-900'
							}}"
					>
						{{this.counts.newCustomers}}
					</div>
					<div
						class="text-xs mt-1
							{{if
								this.hasNewCustomers
								'text-purple-600'
								'text-gray-600'
							}}"
					>
						{{t
							"dashboard.today.customers-hint"
						}}
					</div>
				</div>

				{{#if this.settings.reservations_enabled}}
					<div
						class="bg-orange-50 border border-orange-200 rounded-lg p-4"
					>
						<div
							class="flex items-center gap-2 mb-2"
						>
							<Calendar
								class="h-4 w-4 text-orange-600"
							/>
							<span
								class="text-xs font-medium text-orange-700"
							>
								{{t
									"dashboard.today.reservations"
								}}
							</span>
						</div>
						<div
							class="text-2xl font-bold text-orange-900"
						>
							{{this.counts.newReservations}}
						</div>
						<div
							class="text-xs text-orange-600 mt-1"
						>{{t
								"dashboard.today.reservations-hint"
							}}</div>
					</div>
				{{/if}}
			</div>
		{{/if}}
	</template>
}
