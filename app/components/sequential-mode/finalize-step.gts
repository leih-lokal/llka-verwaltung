/**
 * Sequential Mode - Step 3: Finalization
 * Date selection, identity confirmation, and rental creation
 */

import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { service } from '@ember/service';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { addDays, isSameDay } from 'date-fns';
import { modifier } from 'ember-modifier';

import { Button } from '@/components/ui/button';
import { Calendar } from '@/components/ui/calendar';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import {
	Popover,
	PopoverContent,
	PopoverTrigger,
} from '@/components/ui/popover';
import { onDocumentKeydown } from '@/lib/keyboard-shortcuts/dom-modifiers';
import { collections } from '@/lib/pocketbase/client';
import { dateToLocalString, formatCurrency } from '@/lib/utils/formatting';
import { getMultipleItemAvailability } from '@/lib/utils/item-availability';

import type { ItemAvailability } from '@/lib/utils/item-availability';
import type GlobalSequentialModeService from '@/services/global-sequential-mode';
import type ToastService from '@/services/toast';
import type UiService from '@/services/ui';
import type { Rental } from '@/types';
import type Owner from '@ember/owner';
import { t } from 'ember-intl';

import CalendarIcon from '~icons/lucide/calendar';
import CheckCircle2 from '~icons/lucide/circle-check';
import Loader2 from '~icons/lucide/loader-circle';
import { currentLocale, translate } from '@/lib/i18n';

function padIid(iid: number | undefined) {
	return String(iid).padStart(4, '0');
}

function formatDateDisplay(date: Date): string {
	return date.toLocaleDateString(currentLocale(), {
		day: '2-digit',
		month: 'long',
		year: 'numeric',
	});
}

export default class FinalizeStep extends Component {
	@service declare toast: ToastService;
	@service declare ui: UiService;
	@service('global-sequential-mode')
	declare seq: GlobalSequentialModeService;

	@tracked showDatePicker = false;
	@tracked localEmployee: string;
	@tracked isCreating = false;

	today = new Date();
	hadEmployeeOnEntry: boolean;

	constructor(owner: Owner, args: object) {
		super(owner, args);
		this.localEmployee =
			this.seq.employee || this.ui.currentIdentity || '';
		this.hadEmployeeOnEntry = !!this.localEmployee;
	}

	/**
	 * Without an employee the field takes focus; otherwise the dialog itself,
	 * where Radix leaves focus when the previous step's input unmounts.
	 */
	initialFocus = modifier((element: HTMLElement) => {
		if (this.hadEmployeeOnEntry) {
			element.closest<HTMLElement>(
				'[data-slot="dialog-content"]',
			)?.focus();
		} else {
			element.querySelector<HTMLInputElement>(
				'#employee',
			)?.focus();
		}
	});

	// Enter creates the rental, as the "↵ Weiter" hint says; a focused button
	// or the date picker keeps Enter for itself.
	handleKeyDown = (event: KeyboardEvent) => {
		if (
			event.key !== 'Enter' ||
			event.repeat ||
			event.defaultPrevented
		)
			return;
		const active = document.activeElement;
		if (
			active?.tagName === 'BUTTON' ||
			active?.closest('[data-slot="popover-content"]')
		) {
			return;
		}
		event.preventDefault();
		if (!this.isCreating && this.trimmedEmployee)
			void this.handleCreateRental();
	};

	get trimmedEmployee() {
		return this.localEmployee.trim();
	}

	get differsFromIdentity() {
		return (
			!!this.ui.currentIdentity &&
			this.ui.currentIdentity !== this.localEmployee
		);
	}

	get depositDisplay() {
		return formatCurrency(this.seq.totalDeposit);
	}

	get expectedDateDisplay() {
		return formatDateDisplay(this.seq.expectedDate);
	}

	weeksVariant = (weeks: number) =>
		isSameDay(this.seq.expectedDate, addDays(this.today, weeks * 7))
			? 'default'
			: 'outline';

	setWeeksFromNow = (weeks: number) => {
		this.seq.pickedDate = addDays(new Date(), weeks * 7);
		this.showDatePicker = false;
	};

	setShowDatePicker = (open: boolean) => {
		this.showDatePicker = open;
	};

	handleSelectDate = (date: unknown) => {
		if (date instanceof Date) {
			this.seq.pickedDate = date;
			this.showDatePicker = false;
		}
	};

	handleEmployeeInput = (event: Event) => {
		this.localEmployee = (event.target as HTMLInputElement).value;
	};

	isGone = () => isDestroying(this) || isDestroyed(this);

	handleCreateRental = async () => {
		const { selectedCustomer, selectedItems, expectedDate } =
			this.seq;
		const employee = this.trimmedEmployee;

		if (!selectedCustomer) {
			this.toast.error(
				translate(
					'sequential.finalize.customer-required',
				),
			);
			return;
		}

		if (selectedItems.length === 0) {
			this.toast.error(
				translate('sequential.finalize.items-required'),
			);
			return;
		}

		if (!employee) {
			this.toast.error(
				translate(
					'sequential.finalize.employee-required',
				),
			);
			document.querySelector<HTMLInputElement>(
				'#employee',
			)?.focus();
			return;
		}

		this.isCreating = true;

		try {
			// Re-check right before create: copies may have been rented since the
			// items step looked. Fail closed if the check itself fails.
			let availability: Map<string, ItemAvailability>;
			try {
				availability =
					await getMultipleItemAvailability(
						selectedItems.map(
							({ item }) => item.id,
						),
					);
			} catch {
				if (this.isGone()) return;
				this.toast.error(
					translate(
						'rentals.sheet.toast.availability-error',
					),
				);
				return;
			}
			if (this.isGone()) return;

			for (const { item, quantity } of selectedItems) {
				const itemAvailability = availability.get(
					item.id,
				);
				if (
					!itemAvailability ||
					quantity >
						itemAvailability.availableCopies
				) {
					this.toast.error(
						translate(
							'rentals.sheet.toast.item-copies-limit',
							{
								item: `${item.name} (#${padIid(item.iid)})`,
								available:
									itemAvailability?.availableCopies ??
									0,
								total:
									itemAvailability?.totalCopies ??
									0,
							},
						),
					);
					return;
				}
			}

			const requestedCopies: Record<string, number> = {};
			for (const { item, quantity } of selectedItems) {
				if (quantity > 1)
					requestedCopies[item.id] = quantity;
			}

			const rentalData: Partial<Rental> = {
				customer: selectedCustomer.id,
				items: selectedItems.map(({ item }) => item.id),
				requested_copies:
					Object.keys(requestedCopies).length > 0
						? requestedCopies
						: undefined,
				deposit: selectedItems.reduce(
					(sum, { item, quantity }) =>
						sum +
						(item.deposit || 0) * quantity,
					0,
				),
				deposit_back: 0,
				rented_on: dateToLocalString(new Date()),
				expected_on: dateToLocalString(expectedDate),
				employee,
			};

			await collections.rentals().create<Rental>(rentalData);
			if (this.isGone()) return;

			// the summary step shows this date, which must not move with the clock
			this.seq.pickedDate = expectedDate;
			this.seq.employee = employee;

			this.toast.success(
				translate('rentals.sheet.toast.created'),
			);
			this.seq.goNext();
		} catch (err) {
			console.error('Error creating rental:', err);
			if (this.isGone()) return;
			this.toast.error(
				translate('sequential.finalize.create-error'),
			);
		} finally {
			if (!this.isGone()) this.isCreating = false;
		}
	};

	<template>
		<div
			class="flex gap-6"
			{{this.initialFocus}}
			{{onDocumentKeydown this.handleKeyDown}}
		>
			<div class="flex-1 min-w-0 space-y-8">
				<div>
					<Label
						@class="text-lg font-semibold mb-4 block"
					>{{t
							"sequential.finalize.expected-on"
						}}</Label>
					<div class="space-y-4">
						<div
							class="grid grid-cols-3 gap-4"
						>
							<Button
								@type="button"
								@size="lg"
								@variant={{this.weeksVariant
									1
								}}
								@class="h-20 text-xl font-semibold"
								{{on
									"click"
									(fn
										this.setWeeksFromNow
										1
									)
								}}
							>
								{{t
									"sequential.finalize.plus-weeks"
									count=1
								}}
							</Button>
							<Button
								@type="button"
								@size="lg"
								@variant={{this.weeksVariant
									2
								}}
								@class="h-20 text-xl font-semibold"
								{{on
									"click"
									(fn
										this.setWeeksFromNow
										2
									)
								}}
							>
								{{t
									"sequential.finalize.plus-weeks"
									count=2
								}}
							</Button>
							<Button
								@type="button"
								@size="lg"
								@variant={{this.weeksVariant
									3
								}}
								@class="h-20 text-xl font-semibold"
								{{on
									"click"
									(fn
										this.setWeeksFromNow
										3
									)
								}}
							>
								{{t
									"sequential.finalize.plus-weeks"
									count=3
								}}
							</Button>
						</div>

						<Popover
							@open={{this.showDatePicker}}
							@onOpenChange={{this.setShowDatePicker}}
						>
							<PopoverTrigger
								@asChild={{true}}
								as |trigger|
							>
								<Button
									@variant="outline"
									@size="lg"
									@class="w-full h-14 text-lg justify-start font-normal"
									{{trigger.modifiers}}
								>
									<CalendarIcon
										class="mr-2 h-5 w-5"
									/>
									{{this.expectedDateDisplay}}
								</Button>
							</PopoverTrigger>
							<PopoverContent
								@class="w-auto p-0"
								@align="start"
							>
								<Calendar
									@mode="single"
									@selected={{this.seq.expectedDate}}
									@onSelect={{this.handleSelectDate}}
								/>
							</PopoverContent>
						</Popover>
					</div>
				</div>

				<div>
					<Label
						@for="employee"
						@class="text-lg font-semibold mb-4 block"
					>
						{{t
							"sequential.finalize.employee"
						}}
					</Label>
					<div class="space-y-2">
						<Input
							@class="h-14 text-xl"
							id="employee"
							value={{this.localEmployee}}
							placeholder={{t
								"sequential.finalize.employee-placeholder"
							}}
							autocomplete="off"
							{{on
								"input"
								this.handleEmployeeInput
							}}
						/>
						{{#if this.ui.currentIdentity}}
							{{#if
								this.differsFromIdentity
							}}
								<p
									class="text-sm text-amber-600"
								>
									{{t
										"sequential.finalize.differs"
										identity=this.ui.currentIdentity
									}}
								</p>
							{{/if}}
						{{else}}
							<p
								class="text-sm text-muted-foreground"
							>
								{{t
									"sequential.finalize.employee-hint"
								}}
							</p>
						{{/if}}
					</div>
				</div>

				{{#if this.trimmedEmployee}}
					<Button
						@disabled={{this.isCreating}}
						@size="lg"
						@class="w-full h-16 text-2xl font-semibold"
						{{on
							"click"
							this.handleCreateRental
						}}
					>
						{{#if this.isCreating}}
							<Loader2
								class="mr-2 h-6 w-6 animate-spin"
							/>
							{{t
								"sequential.finalize.creating"
							}}
						{{else}}
							<CheckCircle2
								class="mr-2 h-6 w-6"
							/>
							{{t
								"sequential.finalize.create"
							}}
						{{/if}}
					</Button>
				{{/if}}
			</div>

			<div class="w-80 shrink-0 border-l pl-6">
				<div
					class="p-4 rounded-lg bg-muted/50 space-y-2"
				>
					<div class="flex justify-between">
						<span
							class="text-muted-foreground"
						>{{t
								"sequential.finalize.customer"
							}}</span>
						<span class="font-semibold">
							#{{padIid
								this.seq.selectedCustomer.iid
							}}
							{{this.seq.selectedCustomer.firstname}}
							{{this.seq.selectedCustomer.lastname}}
						</span>
					</div>
					<div class="flex justify-between">
						<span
							class="text-muted-foreground"
						>{{t
								"sequential.finalize.items"
							}}</span>
						<span
							class="font-semibold"
						>{{this.seq.selectedItems.length}}</span>
					</div>
					<div class="flex justify-between">
						<span
							class="text-muted-foreground"
						>{{t
								"sequential.finalize.deposit"
							}}</span>
						<span
							class="font-semibold text-lg"
						>
							{{this.depositDisplay}}
						</span>
					</div>
				</div>
			</div>
		</div>
	</template>
}
