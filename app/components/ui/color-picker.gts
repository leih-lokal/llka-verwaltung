/**
 * Colour input with a swatch, a preset popover and a row of quick presets
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { type Registry as Services, service } from '@ember/service';
import { htmlSafe } from '@ember/template';
import { t } from 'ember-intl';
import { eq } from 'ember-truth-helpers';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import {
	Popover,
	PopoverContent,
	PopoverTrigger,
} from '@/components/ui/popover';
import { cn } from '@/lib/utils';
import type ToastService from '@/services/toast';

function isValidCssColor(color: string): boolean {
	if (!color || color.trim() === '') return false;
	const testEl = new Option();
	testEl.style.color = color;
	return testEl.style.color !== '';
}

const COLOR_PRESETS = [
	{ key: 'orange', value: 'oklch(0.515 0.283 27.87)' },
	{ key: 'blue', value: 'oklch(0.55 0.2 250)' },
	{ key: 'green', value: 'oklch(0.55 0.2 145)' },
	{ key: 'violet', value: 'oklch(0.55 0.2 300)' },
	{ key: 'red', value: 'oklch(0.55 0.25 25)' },
	{ key: 'turquoise', value: 'oklch(0.6 0.15 195)' },
	{ key: 'pink', value: 'oklch(0.6 0.2 350)' },
	{ key: 'yellow', value: 'oklch(0.75 0.15 85)' },
];

const QUICK_PRESETS = COLOR_PRESETS.slice(0, 6);

const bg = (color: string) => htmlSafe(`background-color: ${color}`);
const presetName = (key: string) => `settings.color-picker.preset.${key}`;

interface ColorPickerSignature {
	Args: {
		value: string;
		onChange: (value: string) => void;
		class?: string;
	};
}

export class ColorPicker extends Component<ColorPickerSignature> {
	@service declare intl: Services['intl'];
	@service declare toast: ToastService;

	@tracked draft: string | null = null;

	get inputValue() {
		return this.draft ?? this.args.value;
	}

	handleInput = (event: Event) => {
		this.draft = (event.target as HTMLInputElement).value;
	};

	handleBlur = () => {
		const value = this.inputValue;
		this.draft = null;
		if (value === this.args.value) return;
		if (isValidCssColor(value)) {
			this.args.onChange(value);
		} else {
			this.toast.error(
				this.intl.t('settings.color-picker.invalid'),
			);
		}
	};

	pick = (value: string) => {
		this.draft = null;
		this.args.onChange(value);
	};

	<template>
		<div class={{cn "space-y-3" @class}}>
			<div class="flex items-center gap-3">
				<Popover>
					<PopoverTrigger
						@asChild={{true}}
						as |trigger|
					>
						<Button
							@variant="outline"
							@class="w-12 h-10 p-1 border-2"
							style={{bg @value}}
							aria-label={{t
								"settings.color-picker.choose"
							}}
							{{trigger.modifiers}}
						>
							<span
								class="sr-only"
							>{{t
									"settings.color-picker.choose"
								}}</span>
						</Button>
					</PopoverTrigger>
					<PopoverContent
						@class="w-64 p-3"
						@align="start"
					>
						<div class="space-y-3">
							<p
								class="text-sm font-medium"
							>{{t
									"settings.color-picker.presets"
								}}</p>
							<div
								class="grid grid-cols-4 gap-2"
							>
								{{#each
									COLOR_PRESETS
									as |preset|
								}}
									<button
										type="button"
										class={{cn
											"w-full aspect-square border-2 transition-all hover:scale-110"
											(if
												(eq
													@value
													preset.value
												)
												"ring-2 ring-offset-2 ring-primary"
											)
										}}
										style={{bg
											preset.value
										}}
										title={{t
											(presetName
												preset.key
											)
										}}
										aria-label={{t
											(presetName
												preset.key
											)
										}}
										{{on
											"click"
											(fn
												this.pick
												preset.value
											)
										}}
									></button>
								{{/each}}
							</div>
						</div>
					</PopoverContent>
				</Popover>
				<Input
					value={{this.inputValue}}
					placeholder={{t
						"settings.color-picker.placeholder"
					}}
					@class="flex-1 font-mono text-sm"
					{{on "input" this.handleInput}}
					{{on "blur" this.handleBlur}}
				/>
			</div>

			<div class="flex flex-wrap gap-1.5">
				{{#each QUICK_PRESETS as |preset|}}
					<button
						type="button"
						class={{cn
							"px-2 py-1 text-xs border transition-colors hover:bg-accent"
							(if
								(eq
									@value
									preset.value
								)
								"bg-accent border-primary"
							)
						}}
						{{on
							"click"
							(fn
								this.pick
								preset.value
							)
						}}
					>{{t (presetName preset.key)}}</button>
				{{/each}}
			</div>
		</div>
	</template>
}
