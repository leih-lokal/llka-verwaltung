/**
 * Settings tab: opening hours per weekday
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { concat, fn, get } from '@ember/helper';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import { type Registry as Services, service } from '@ember/service';
import { t } from 'ember-intl';
import { Button } from '@/components/ui/button';
import {
	Card,
	CardContent,
	CardDescription,
	CardHeader,
	CardTitle,
} from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Switch } from '@/components/ui/switch';
import type SettingsService from '@/services/settings';
import type ToastService from '@/services/toast';
import Clock from '~icons/lucide/clock';

const WEEKDAYS = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'] as const;

interface DayConfig {
	enabled: boolean;
	open: string;
	close: string;
}

type WeekConfig = Record<string, DayConfig>;

function hoursToWeekConfig(hours: [string, string, string][]): WeekConfig {
	const config: WeekConfig = {};
	for (const key of WEEKDAYS) {
		config[key] = { enabled: false, open: '09:00', close: '17:00' };
	}
	for (const [day, open, close] of hours) {
		if (config[day]) config[day] = { enabled: true, open, close };
	}
	return config;
}

function weekConfigToHours(config: WeekConfig): [string, string, string][] {
	return WEEKDAYS.filter((key) => config[key].enabled).map((key) => [
		key,
		config[key].open,
		config[key].close,
	]);
}

export class OpeningHoursTab extends Component {
	@service declare intl: Services['intl'];
	@service declare settings: SettingsService;
	@service declare toast: ToastService;

	@tracked weekConfig: WeekConfig;
	@tracked isSaving = false;

	constructor(owner: Owner, args: object) {
		super(owner, args);
		this.weekConfig = hoursToWeekConfig(
			this.settings.opening_hours,
		);
	}

	updateDay = (day: string, update: Partial<DayConfig>) => {
		this.weekConfig = {
			...this.weekConfig,
			[day]: { ...this.weekConfig[day], ...update },
		};
	};

	setEnabled = (day: string, enabled: boolean) =>
		this.updateDay(day, { enabled });

	setTime = (day: string, field: 'open' | 'close', e: Event) =>
		this.updateDay(day, {
			[field]: (e.target as HTMLInputElement).value,
		});

	handleSave = async () => {
		this.isSaving = true;
		try {
			const success = await this.settings.updateSettings({
				opening_hours: weekConfigToHours(
					this.weekConfig,
				),
			});
			if (success) {
				this.toast.success(
					this.intl.t(
						'settings.opening-hours.saved',
					),
				);
			}
		} catch (error) {
			console.error('Failed to save opening hours:', error);
			this.toast.error(
				this.intl.t(
					'settings.opening-hours.save-error',
				),
			);
		} finally {
			if (!isDestroying(this) && !isDestroyed(this))
				this.isSaving = false;
		}
	};

	<template>
		<div class="space-y-6">
			<Card>
				<CardHeader>
					<CardTitle
						@class="flex items-center gap-2"
					>
						<Clock class="h-5 w-5" />
						{{t
							"settings.opening-hours.title"
						}}
					</CardTitle>
					<CardDescription>
						{{t
							"settings.opening-hours.description"
						}}
					</CardDescription>
				</CardHeader>
				<CardContent @class="space-y-3">
					{{#each WEEKDAYS as |key|}}
						{{#let
							(get
								this.weekConfig
								key
							)
							as |day|
						}}
							<div
								class="flex items-center gap-4 py-2 border-b last:border-b-0"
							>
								<Switch
									id={{concat
										"day-"
										key
									}}
									@checked={{day.enabled}}
									@onCheckedChange={{fn
										this.setEnabled
										key
									}}
								/>
								<Label
									@for={{concat
										"day-"
										key
									}}
									@class="w-28 font-medium"
								>
									{{t
										(concat
											"settings.opening-hours.day."
											key
										)
									}}
								</Label>
								{{#if
									day.enabled
								}}
									<div
										class="flex items-center gap-2"
									>
										<Input
											@type="time"
											value={{day.open}}
											@class="w-32"
											{{on
												"input"
												(fn
													this.setTime
													key
													"open"
												)
											}}
										/>
										<span
											class="text-muted-foreground"
										>–</span>
										<Input
											@type="time"
											value={{day.close}}
											@class="w-32"
											{{on
												"input"
												(fn
													this.setTime
													key
													"close"
												)
											}}
										/>
									</div>
								{{else}}
									<span
										class="text-sm text-muted-foreground"
									>{{t
											"settings.opening-hours.closed"
										}}</span>
								{{/if}}
							</div>
						{{/let}}
					{{/each}}
				</CardContent>
			</Card>

			<div class="flex justify-end">
				<Button
					@disabled={{this.isSaving}}
					{{on "click" this.handleSave}}
				>
					{{if
						this.isSaving
						(t "settings.saving")
						(t "settings.save")
					}}
				</Button>
			</div>
		</div>
	</template>
}
