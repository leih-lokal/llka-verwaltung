/**
 * Sequential Mode - Step 4: Summary
 * Display Pfand amount prominently for writing on envelope
 */

import { on } from '@ember/modifier';
import { service } from '@ember/service';
import Component from '@glimmer/component';
import { t } from 'ember-intl';

import { Button } from '@/components/ui/button';
import {
	autofocus,
	onDocumentKeydown,
} from '@/lib/keyboard-shortcuts/dom-modifiers';
import { formatCurrency } from '@/lib/utils/formatting';

import type GlobalSequentialModeService from '@/services/global-sequential-mode';

import CheckCircle2 from '~icons/lucide/circle-check';
import { currentLocale } from '@/lib/i18n';

function padIid(iid: number | undefined) {
	return String(iid).padStart(4, '0');
}

export default class SummaryStep extends Component {
	@service('global-sequential-mode')
	declare seq: GlobalSequentialModeService;

	get itemIds() {
		return this.seq.selectedItems
			.map(({ item }) => `#${padIid(item.iid)}`)
			.join(', ');
	}

	get returnDate() {
		return this.seq.expectedDate.toLocaleDateString(
			currentLocale(),
			{
				day: '2-digit',
				month: '2-digit',
				year: 'numeric',
			},
		);
	}

	handleDismiss = () => {
		this.seq.setOpen(false);
	};

	handleKeyDown = (event: KeyboardEvent) => {
		if (event.key === 'Enter') {
			event.preventDefault();
			this.handleDismiss();
		}
	};

	<template>
		<div
			class="flex flex-col items-center justify-center h-full py-12"
			{{onDocumentKeydown this.handleKeyDown}}
		>
			<div class="mb-12">
				<div class="text-center mb-4">
					<h2
						class="text-3xl font-bold text-muted-foreground mb-2"
					>{{t "sequential.summary.deposit"}}</h2>
				</div>
				<div class="relative">
					<div
						class="absolute inset-0 bg-primary/10 blur-3xl rounded-full"
					></div>
					<div
						class="relative bg-gradient-to-br from-primary to-primary/80 text-primary-foreground rounded-2xl p-12 shadow-2xl border-4 border-primary"
					>
						<div
							class="text-7xl font-bold tabular-nums text-center"
						>
							{{formatCurrency
								this.seq.totalDeposit
							}}
						</div>
					</div>
				</div>
			</div>

			<div
				class="text-2xl font-semibold text-muted-foreground mb-12"
			>
				{{t "sequential.summary.note-on-envelope"}}
			</div>

			<div
				class="w-full max-w-md space-y-4 bg-muted/30 rounded-lg p-6"
			>
				<div
					class="flex justify-between items-center py-2 border-b border-border"
				>
					<span
						class="text-muted-foreground font-medium"
					>{{t
							"sequential.summary.customer"
						}}</span>
					<span class="font-semibold text-lg">
						#{{padIid
							this.seq.selectedCustomer.iid
						}}
						{{this.seq.selectedCustomer.firstname}}
						{{this.seq.selectedCustomer.lastname}}
					</span>
				</div>

				<div
					class="flex justify-between items-center py-2 border-b border-border"
				>
					<span
						class="text-muted-foreground font-medium"
					>{{t "sequential.summary.items"}}</span>
					<span
						class="font-semibold text-lg"
					>{{this.itemIds}}</span>
				</div>

				<div
					class="flex justify-between items-center py-2"
				>
					<span
						class="text-muted-foreground font-medium"
					>{{t
							"sequential.summary.return"
						}}</span>
					<span
						class="font-semibold text-lg"
					>{{this.returnDate}}</span>
				</div>
			</div>

			<Button
				@type="button"
				@size="lg"
				@class="mt-12 h-16 px-8 text-xl"
				{{on "click" this.handleDismiss}}
				{{autofocus}}
			>
				<CheckCircle2 class="mr-2 h-6 w-6" />
				{{t "sequential.summary.done"}}
			</Button>

			<div class="mt-4 text-muted-foreground text-sm">
				{{t "sequential.summary.enter-hint"}}
			</div>
		</div>
	</template>
}
