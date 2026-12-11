import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { concat } from '@ember/helper';
import { on } from '@ember/modifier';
import { t } from 'ember-intl';
import { Button } from '@/components/ui/button';
import { Checkbox } from '@/components/ui/checkbox';
import {
	Dialog,
	DialogContent,
	DialogDescription,
	DialogFooter,
	DialogHeader,
	DialogTitle,
} from '@/components/ui/dialog';
import { FormattedId } from '@/components/ui/formatted-id';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { formatCurrency } from '@/lib/utils/formatting';
import { getCopyCount, type InstanceData } from '@/lib/utils/instance-data';
import {
	getReturnedCopyCount,
	type ReturnedItemsData,
} from '@/lib/utils/partial-returns';
import type { Item } from '@/types';
import MinusIcon from '~icons/lucide/minus';
import PlusIcon from '~icons/lucide/plus';

interface RowSignature {
	Args: {
		item: Item;
		requestedCopies: number;
		alreadyReturned: number;
		selectedCount: number;
		onChange: (itemId: string, count: number) => void;
	};
}

class PartialReturnRow extends Component<RowSignature> {
	get remainingCopies() {
		return this.args.requestedCopies - this.args.alreadyReturned;
	}

	get depositPerCopy() {
		return this.args.item.deposit || 0;
	}

	get isChecked() {
		return this.args.selectedCount > 0;
	}

	get showCounter() {
		return this.remainingCopies > 1 && this.isChecked;
	}

	get atMinimum() {
		return this.args.selectedCount <= 1;
	}

	get atMaximum() {
		return this.args.selectedCount >= this.remainingCopies;
	}

	toggle = (checked: boolean) =>
		this.args.onChange(
			this.args.item.id,
			checked ? this.remainingCopies : 0,
		);

	less = () =>
		this.args.onChange(
			this.args.item.id,
			Math.max(1, this.args.selectedCount - 1),
		);

	more = () =>
		this.args.onChange(
			this.args.item.id,
			Math.min(
				this.remainingCopies,
				this.args.selectedCount + 1,
			),
		);

	<template>
		{{#if this.remainingCopies}}
			<div class="border rounded-lg p-4">
				<div class="flex items-start justify-between">
					<div class="flex-1">
						<div
							class="flex items-center gap-2 mb-2"
						>
							<Checkbox
								id={{concat
									"partial-return-"
									@item.id
								}}
								aria-describedby={{concat
									"partial-return-"
									@item.id
									"-status"
								}}
								@checked={{this.isChecked}}
								@onCheckedChange={{this.toggle}}
							/>
							<label
								for={{concat
									"partial-return-"
									@item.id
								}}
								class="flex items-center gap-2 cursor-pointer"
							>
								<FormattedId
									@id={{@item.iid}}
									@size="md"
									@class="mr-2"
								/>
								<span
									class="font-semibold"
								>{{@item.name}}</span>
							</label>
						</div>

						<div
							id={{concat
								"partial-return-"
								@item.id
								"-status"
							}}
							class="text-sm text-muted-foreground ml-6"
						>
							{{t
								"rentals.partial-return.outstanding"
								remaining=this.remainingCopies
								requested=@requestedCopies
							}}
							{{#if @alreadyReturned}}
								{{t
									"rentals.partial-return.already-returned"
									count=@alreadyReturned
								}}
							{{/if}}
							{{#if
								this.depositPerCopy
							}}
								•
								{{t
									"rentals.partial-return.deposit-per-copy"
									amount=(formatCurrency
										this.depositPerCopy
									)
								}}
							{{/if}}
						</div>

						{{#if this.showCounter}}
							<div
								class="flex items-center gap-2 ml-6 mt-2"
							>
								<Label
									@class="text-xs"
								>{{t
										"rentals.partial-return.count"
									}}</Label>
								<Button
									@variant="outline"
									@size="sm"
									@disabled={{this.atMinimum}}
									aria-label={{t
										"rentals.partial-return.decrease"
										name=@item.name
									}}
									{{on
										"click"
										this.less
									}}
								>
									<MinusIcon
										class="h-3 w-3"
									/>
								</Button>
								<span
									class="font-mono font-semibold w-8 text-center"
								>
									{{@selectedCount}}
								</span>
								<Button
									@variant="outline"
									@size="sm"
									@disabled={{this.atMaximum}}
									aria-label={{t
										"rentals.partial-return.increase"
										name=@item.name
									}}
									{{on
										"click"
										this.more
									}}
								>
									<PlusIcon
										class="h-3 w-3"
									/>
								</Button>
							</div>
						{{/if}}
					</div>
				</div>
			</div>
		{{/if}}
	</template>
}

interface PartialReturnDialogSignature {
	Args: {
		open: boolean;
		onOpenChange: (open: boolean) => void;
		items: Item[];
		instanceData: InstanceData;
		returnedItems?: ReturnedItemsData;
		isLoading?: boolean;
		/** Returns true when the return was stored */
		onConfirm: (
			itemsToReturn: ReturnedItemsData,
			deposit: number,
		) => Promise<boolean>;
	};
}

class PartialReturnDialog extends Component<PartialReturnDialogSignature> {
	@tracked itemsToReturn: ReturnedItemsData = {};
	@tracked deposit = 0;

	get nothingSelected() {
		return (
			Object.keys(this.itemsToReturn).length === 0 ||
			this.args.isLoading
		);
	}

	requested = (item: Item) =>
		getCopyCount(this.args.instanceData, item.id);

	returned = (item: Item) =>
		getReturnedCopyCount(this.args.returnedItems, item.id);

	selected = (item: Item) => this.itemsToReturn[item.id] || 0;

	setCount = (itemId: string, count: number) => {
		const next = { ...this.itemsToReturn, [itemId]: count };
		if (!count) delete next[itemId];
		this.itemsToReturn = next;
	};

	setDeposit = (event: Event) => {
		this.deposit =
			parseFloat((event.target as HTMLInputElement).value) ||
			0;
	};

	reset = () => {
		this.itemsToReturn = {};
		this.deposit = 0;
	};

	cancel = () => {
		this.args.onOpenChange(false);
		this.reset();
	};

	confirm = async () => {
		const stored = await this.args.onConfirm(
			this.itemsToReturn,
			this.deposit,
		);
		if (stored && !isDestroying(this) && !isDestroyed(this))
			this.reset();
	};

	<template>
		<Dialog @open={{@open}} @onOpenChange={{@onOpenChange}}>
			<DialogContent
				@class="max-w-2xl max-h-[80vh] overflow-y-auto"
			>
				<DialogHeader>
					<DialogTitle>{{t
							"rentals.partial-return.title"
						}}</DialogTitle>
					<DialogDescription>
						{{t
							"rentals.partial-return.description"
						}}
					</DialogDescription>
				</DialogHeader>

				<div class="space-y-4 py-4">
					{{#each @items key="id" as |item|}}
						<PartialReturnRow
							@item={{item}}
							@requestedCopies={{this.requested
								item
							}}
							@alreadyReturned={{this.returned
								item
							}}
							@selectedCount={{this.selected
								item
							}}
							@onChange={{this.setCount}}
						/>
					{{/each}}

					<div class="border-t pt-4">
						<Label
							@for="partial_deposit_back"
						>{{t
								"rentals.partial-return.deposit-back"
							}}</Label>
						<Input
							id="partial_deposit_back"
							@type="number"
							step="0.01"
							value={{this.deposit}}
							@class="mt-1"
							placeholder={{t
								"rentals.partial-return.amount-placeholder"
							}}
							{{on
								"input"
								this.setDeposit
							}}
						/>
						<p
							class="text-xs text-muted-foreground mt-1"
						>
							{{t
								"rentals.partial-return.amount-hint"
							}}
						</p>
					</div>
				</div>

				<DialogFooter>
					<Button
						@variant="outline"
						{{on "click" this.cancel}}
					>
						{{t "common.cancel"}}
					</Button>
					<Button
						@disabled={{this.nothingSelected}}
						{{on "click" this.confirm}}
					>
						{{t
							"rentals.partial-return.confirm"
						}}
					</Button>
				</DialogFooter>
			</DialogContent>
		</Dialog>
	</template>
}

export { PartialReturnDialog };
