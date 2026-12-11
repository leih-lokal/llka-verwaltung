/**
 * Sequential Mode - Step 2: Items Selection
 * Multi-item selection with quantity support and preview panel
 */

import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { guidFor } from '@ember/object/internals';
import { service } from '@ember/service';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { and, eq, gt, not, or } from 'ember-truth-helpers';

import { translate } from '@/lib/i18n';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import {
	autofocus,
	scrollIntoViewWhen,
} from '@/lib/keyboard-shortcuts/dom-modifiers';
import { collections, pb } from '@/lib/pocketbase/client';
import { cn } from '@/lib/utils';
import { formatCurrency } from '@/lib/utils/formatting';
import { getMultipleItemAvailability } from '@/lib/utils/item-availability';

import type { ItemAvailability } from '@/lib/utils/item-availability';
import type GlobalSequentialModeService from '@/services/global-sequential-mode';
import type ToastService from '@/services/toast';
import type { Item } from '@/types';
import type Owner from '@ember/owner';
import { t } from 'ember-intl';

import ChevronRight from '~icons/lucide/chevron-right';
import Loader2 from '~icons/lucide/loader-circle';
import Minus from '~icons/lucide/minus';
import Package from '~icons/lucide/package';
import Plus from '~icons/lucide/plus';
import X from '~icons/lucide/x';

function padIid(iid: number | undefined) {
	return String(iid).padStart(4, '0');
}

interface PreviewRow {
	item: Item;
	quantity: number;
	hasMultipleCopies: boolean;
	totalDeposit: number;
	availability: ItemAvailability | undefined;
	maxQuantity: number;
	isShort: boolean;
}

export default class ItemsStep extends Component {
	@service declare toast: ToastService;
	@service('global-sequential-mode')
	declare seq: GlobalSequentialModeService;

	@tracked searchQuery = '';
	@tracked results: Item[] = [];
	@tracked isSearching = false;
	@tracked selectedIndex = 0;
	// no entry = unknown (loading or failed): the finalize step re-checks
	@tracked availability = new Map<string, ItemAvailability>();

	searchTimer?: ReturnType<typeof setTimeout>;
	requestId = 0;
	availabilityRequestId = 0;

	listboxId = `${guidFor(this)}-listbox`;

	optionId = (index: number) => `${this.listboxId}-option-${index}`;

	constructor(owner: Owner, args: object) {
		super(owner, args);
		void this.loadAvailability();
	}

	willDestroy() {
		super.willDestroy();
		clearTimeout(this.searchTimer);
	}

	isGone = () => isDestroying(this) || isDestroyed(this);

	loadAvailability = async () => {
		const missing = this.seq.selectedItems.filter(
			({ item }) => !this.availability.has(item.id),
		);
		if (missing.length === 0) return;

		const requestId = ++this.availabilityRequestId;
		try {
			const fetched = await getMultipleItemAvailability(
				missing.map(({ item }) => item.id),
			);
			if (
				this.isGone() ||
				requestId !== this.availabilityRequestId
			)
				return;
			this.availability = new Map([
				...this.availability,
				...fetched,
			]);
			for (const { item } of missing) {
				if (
					(fetched.get(item.id)
						?.availableCopies ?? 0) === 0
				) {
					this.toast.error(
						translate(
							'sequential.items.no-copy',
							{
								item: `${item.name} (#${padIid(item.iid)})`,
							},
						),
					);
				}
			}
		} catch {
			if (
				this.isGone() ||
				requestId !== this.availabilityRequestId
			)
				return;
			this.toast.warning(
				translate(
					'sequential.items.availability-warning',
				),
			);
		}
	};

	/** Only instock and reserved items can be rented. */
	search = async (searchQuery: string, requestId: number) => {
		this.isSearching = true;
		try {
			const filters = [];
			const isNumeric = /^\d+$/.test(searchQuery);

			if (isNumeric) {
				filters.push(
					`iid=${parseInt(searchQuery, 10)}`,
				);
			}

			filters.push(
				pb.filter(
					'name ~ {:q} || brand ~ {:q} || model ~ {:q}',
					{
						q: searchQuery,
					},
				),
			);

			const result = await collections
				.items()
				.getList<Item>(1, 20, {
					filter: `(${filters.join(' || ')}) && (status='instock' || status='reserved')`,
					sort: isNumeric ? '-iid' : 'name',
				});
			if (this.isGone() || requestId !== this.requestId)
				return;

			this.results = result.items;
			this.selectedIndex = 0;
		} catch (err) {
			console.error('Error searching items:', err);
			if (this.isGone() || requestId !== this.requestId)
				return;
			this.results = [];
		}
		this.isSearching = false;
	};

	get showResults() {
		return !this.isSearching && this.results.length > 0;
	}

	get activeDescendant() {
		return this.showResults
			? this.optionId(this.selectedIndex)
			: undefined;
	}

	get tooShort() {
		return this.searchQuery.length < 2;
	}

	get hasSelection() {
		return this.seq.selectedItems.length > 0;
	}

	get previewRows(): PreviewRow[] {
		const availabilityMap = this.availability;
		return this.seq.selectedItems.map(({ item, quantity }) => {
			const availability = availabilityMap.get(item.id);
			return {
				item,
				quantity,
				hasMultipleCopies: item.copies > 1,
				totalDeposit: (item.deposit || 0) * quantity,
				availability,
				maxQuantity:
					availability?.availableCopies ??
					item.copies,
				isShort:
					!!availability &&
					quantity > availability.availableCopies,
			};
		});
	}

	handleInput = (event: Event) => {
		const searchQuery = (event.target as HTMLInputElement).value;
		this.searchQuery = searchQuery;

		clearTimeout(this.searchTimer);
		const requestId = ++this.requestId;
		if (searchQuery.length < 2) {
			this.results = [];
			this.selectedIndex = 0;
			this.isSearching = false;
			return;
		}
		this.searchTimer = setTimeout(
			() => void this.search(searchQuery, requestId),
			300,
		);
	};

	handleKeyDown = (event: KeyboardEvent) => {
		if (
			event.key === 'Tab' &&
			!event.shiftKey &&
			this.hasSelection
		) {
			event.preventDefault();
			this.seq.goNext();
			return;
		}

		const results = this.results;
		if (results.length === 0) return;

		if (event.key === 'ArrowDown') {
			event.preventDefault();
			this.selectedIndex =
				(this.selectedIndex + 1) % results.length;
		} else if (event.key === 'ArrowUp') {
			event.preventDefault();
			this.selectedIndex =
				(this.selectedIndex - 1 + results.length) %
				results.length;
		} else if (event.key === 'Enter') {
			event.preventDefault();
			const item = results[this.selectedIndex];
			if (item) this.handleAddItem(item, event);
		}
	};

	handleAddItem = (item: Item, event: Event) => {
		if (
			this.seq.selectedItems.some(
				(each) => each.item.id === item.id,
			)
		) {
			this.toast.warning(
				translate('sequential.items.already-added'),
			);
			return;
		}

		this.seq.addItem(item, 1);
		void this.loadAvailability();

		clearTimeout(this.searchTimer);
		this.requestId++;
		this.searchQuery = '';
		this.results = [];
		this.selectedIndex = 0;
		this.isSearching = false;
		(event.currentTarget as HTMLElement)
			.closest('[data-items-step]')
			?.querySelector('input')
			?.focus();
	};

	decrease = (row: PreviewRow) => {
		this.seq.updateItemQuantity(
			row.item.id,
			Math.max(1, row.quantity - 1),
		);
		void this.loadAvailability();
	};

	increase = (row: PreviewRow) => {
		this.seq.updateItemQuantity(
			row.item.id,
			Math.min(row.maxQuantity, row.quantity + 1),
		);
		void this.loadAvailability();
	};

	remove = (itemId: string) => {
		this.seq.removeItem(itemId);
		void this.loadAvailability();
	};

	<template>
		<div class="flex gap-6 h-full" data-items-step>
			<div class="flex-1 flex flex-col">
				<div class="mb-6">
					<Input
						@type="text"
						@class="h-14 text-2xl border-2 border-primary/20 focus-visible:border-primary"
						role="combobox"
						aria-label={{t
							"sequential.items.search-label"
						}}
						aria-autocomplete="list"
						aria-expanded={{if
							this.showResults
							"true"
							"false"
						}}
						aria-controls={{if
							this.showResults
							this.listboxId
						}}
						aria-activedescendant={{this.activeDescendant}}
						placeholder={{t
							"sequential.items.placeholder"
						}}
						value={{this.searchQuery}}
						autocomplete="off"
						{{on "input" this.handleInput}}
						{{on
							"keydown"
							this.handleKeyDown
						}}
						{{autofocus}}
					/>
				</div>

				<div class="flex-1 overflow-y-auto">
					{{#if this.isSearching}}
						<div
							class="flex items-center justify-center py-12"
						>
							<Loader2
								class="h-8 w-8 animate-spin text-muted-foreground"
							/>
						</div>
					{{else if this.tooShort}}
						<div
							class="text-center py-12 text-muted-foreground"
						>
							{{if
								this.hasSelection
								(t
									"sequential.items.search-more"
								)
								(t
									"sequential.too-short"
								)
							}}
						</div>
					{{else if this.showResults}}
						{{! template-lint-disable require-context-role }}
						<div
							id={{this.listboxId}}
							role="listbox"
							aria-label={{t
								"sequential.items.results"
							}}
							class="space-y-2"
						>
							{{#each
								this.results
								key="id"
								as |item index|
							}}
								{{#let
									(eq
										this.selectedIndex
										index
									)
									as |isSelected|
								}}
									{{! template-lint-disable no-invalid-interactive }}
									<div
										id={{this.optionId
											index
										}}
										role="option"
										aria-selected={{if
											isSelected
											"true"
											"false"
										}}
										class={{cn
											"p-4 rounded-lg cursor-pointer transition-all border-2"
											(if
												isSelected
												"bg-primary text-primary-foreground border-primary shadow-lg scale-[1.02]"
												"bg-muted/50 hover:bg-muted border-transparent"
											)
										}}
										{{on
											"click"
											(fn
												this.handleAddItem
												item
											)
										}}
										{{scrollIntoViewWhen
											isSelected
										}}
									>
										<div
											class="flex items-center gap-4"
										>
											<Package
												class="h-6 w-6 shrink-0"
											/>
											<div
												class="flex-1 min-w-0"
											>
												<div
													class="flex items-baseline gap-3 mb-1"
												>
													<span
														class={{cn
															"font-mono font-bold text-lg"
															(if
																isSelected
																"text-primary-foreground"
																"text-primary"
															)
														}}
													>
														#{{padIid
															item.iid
														}}
													</span>
													<span
														class="font-semibold text-lg truncate"
													>{{item.name}}</span>
												</div>
												<div
													class={{cn
														"text-sm"
														(if
															isSelected
															"text-primary-foreground/80"
															"text-muted-foreground"
														)
													}}
												>
													{{#if
														item.brand
													}}
														<span
														>{{item.brand}}</span>
													{{/if}}
													{{#if
														(and
															item.model
															item.brand
														)
													}}
														<span
															class="mx-2"
														>•</span>
													{{/if}}
													{{#if
														item.model
													}}
														<span
														>{{item.model}}</span>
													{{/if}}
													{{#if
														(gt
															item.copies
															1
														)
													}}
														<span
															class="mx-2"
														>•</span>
														<span
														>{{t
																"sequential.items.copies"
																count=item.copies
															}}</span>
													{{/if}}
												</div>
											</div>
											<div
												class="text-lg font-semibold"
											>
												{{formatCurrency
													(or
														item.deposit
														0
													)
												}}
											</div>
										</div>
									</div>
								{{/let}}
							{{/each}}
						</div>
					{{else}}
						<div
							class="text-center py-12 text-muted-foreground"
						>
							{{t
								"sequential.items.none"
							}}
						</div>
					{{/if}}
				</div>

				{{#if this.hasSelection}}
					<div class="mt-6 pt-6 border-t">
						<Button
							@type="button"
							@size="lg"
							@class="w-full h-14 text-xl"
							{{on
								"click"
								this.seq.goNext
							}}
						>
							{{t "sequential.next"}}
							<ChevronRight
								class="ml-2 h-6 w-6"
							/>
						</Button>
					</div>
				{{/if}}
			</div>

			<div class="w-80 border-l pl-6 flex flex-col">
				<h3 class="text-lg font-semibold mb-4">
					{{t
						"sequential.items.selected"
						count=this.seq.selectedItems.length
					}}
				</h3>

				<div class="flex-1 overflow-y-auto space-y-2">
					{{#each
						this.previewRows key="item.id"
						as |row|
					}}
						<div
							class="p-3 rounded-lg bg-muted/50 border border-border"
						>
							<div
								class="flex items-start justify-between gap-2 mb-2"
							>
								<div
									class="flex-1 min-w-0"
								>
									<div
										class="font-mono text-sm text-primary font-semibold mb-1"
									>
										#{{padIid
											row.item.iid
										}}
									</div>
									<div
										class="font-medium text-sm truncate"
									>{{row.item.name}}</div>
								</div>
								<Button
									@variant="ghost"
									@size="sm"
									@class="h-6 w-6 p-0 shrink-0"
									aria-label={{t
										"sequential.items.remove"
										name=row.item.name
									}}
									{{on
										"click"
										(fn
											this.remove
											row.item.id
										)
									}}
								>
									<X
										class="h-4 w-4"
										aria-hidden="true"
									/>
								</Button>
							</div>

							{{#if
								row.hasMultipleCopies
							}}
								<div
									class="flex items-center justify-between pt-2 border-t"
								>
									<div
										class="flex items-center gap-2"
									>
										<Button
											@variant="outline"
											@size="sm"
											@class="h-6 w-6 p-0"
											@disabled={{not
												(gt
													row.quantity
													1
												)
											}}
											aria-label={{t
												"sequential.items.decrease"
												name=row.item.name
											}}
											{{on
												"click"
												(fn
													this.decrease
													row
												)
											}}
										>
											<Minus
												class="h-3 w-3"
												aria-hidden="true"
											/>
										</Button>
										<span
											class="font-mono font-semibold text-sm w-6 text-center"
										>
											{{row.quantity}}
										</span>
										<Button
											@variant="outline"
											@size="sm"
											@class="h-6 w-6 p-0"
											@disabled={{not
												(gt
													row.maxQuantity
													row.quantity
												)
											}}
											aria-label={{t
												"sequential.items.increase"
												name=row.item.name
											}}
											{{on
												"click"
												(fn
													this.increase
													row
												)
											}}
										>
											<Plus
												class="h-3 w-3"
												aria-hidden="true"
											/>
										</Button>
									</div>
									<div
										class="text-sm font-medium"
									>
										{{formatCurrency
											row.totalDeposit
										}}
									</div>
								</div>
							{{else}}
								<div
									class="text-sm font-medium text-muted-foreground"
								>
									{{formatCurrency
										(or
											row.item.deposit
											0
										)
									}}
								</div>
							{{/if}}

							{{#if row.availability}}
								{{#if
									(or
										row.hasMultipleCopies
										row.isShort
									)
								}}
									<div
										class={{cn
											"text-xs mt-1"
											(if
												row.isShort
												"text-destructive"
												"text-muted-foreground"
											)
										}}
									>
										{{if
											row.isShort
											(t
												"sequential.items.only-available"
												available=row.availability.availableCopies
												total=row.availability.totalCopies
											)
											(t
												"sequential.items.available"
												available=row.availability.availableCopies
												total=row.availability.totalCopies
											)
										}}
									</div>
								{{/if}}
							{{/if}}
						</div>
					{{else}}
						<div
							class="text-center py-12 text-muted-foreground text-sm"
						>
							{{t
								"sequential.items.empty"
							}}
						</div>
					{{/each}}
				</div>

				{{#if this.hasSelection}}
					<div
						class="mt-4 pt-4 border-t-2 border-primary"
					>
						<div
							class="flex items-center justify-between bg-primary/10 rounded-lg p-4"
						>
							<span
								class="text-lg font-semibold text-primary"
							>{{t
									"sequential.total-deposit"
								}}</span>
							<span
								class="text-2xl font-bold text-primary"
							>
								{{formatCurrency
									this.seq.totalDeposit
								}}
							</span>
						</div>
					</div>
				{{/if}}
			</div>
		</div>
	</template>
}
