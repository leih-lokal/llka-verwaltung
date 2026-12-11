/**
 * Keyboard Shortcuts Reference Dialog
 * Shows all available shortcuts organized by category
 * Opens with / key or via overflow menu
 */

import { service } from '@ember/service';
import Component from '@glimmer/component';
import { t } from 'ember-intl';
import { translate } from '@/lib/i18n';

import {
	Dialog,
	DialogContent,
	DialogDescription,
	DialogHeader,
	DialogTitle,
} from '@/components/ui/dialog';
import { Label } from '@/components/ui/label';
import { Switch } from '@/components/ui/switch';
import { onDocumentKeydown } from '@/lib/keyboard-shortcuts/dom-modifiers';
import { shouldIgnoreShortcutKey } from '@/lib/keyboard-shortcuts/input-detection';
import { SHORTCUT_REGISTRY } from '@/lib/keyboard-shortcuts/shortcut-registry';

import type { ShortcutDefinition } from '@/lib/keyboard-shortcuts/shortcut-registry';
import type GlobalShortcutsService from '@/services/global-shortcuts';
import type UiService from '@/services/ui';
import type { TOC } from '@ember/component/template-only';

import ArrowRight from '~icons/lucide/arrow-right';
import Eye from '~icons/lucide/eye';
import FolderOpen from '~icons/lucide/folder-open';
import Keyboard from '~icons/lucide/keyboard';
import Navigation from '~icons/lucide/navigation';
import Plus from '~icons/lucide/plus';

const KBD_CLASS =
	'px-2 py-1 bg-background border border-border rounded font-mono text-xs font-semibold';
const ROW_CLASS =
	'flex items-center justify-between px-3 py-2 rounded-lg bg-muted/50 hover:bg-muted transition-colors';

const OPEN_EXTRAS = [
	{
		keys: ['Shift', 'Shift'],
		get description() {
			return translate('shortcuts.action.shift-shift');
		},
	},
];

const upper = (value: string) => value.toUpperCase();
const secondKey = (shortcut: ShortcutDefinition) =>
	shortcut.sequence[1].toUpperCase();

interface ShortcutSectionSignature {
	Args: {
		title: string;
		firstKey: string;
		shortcuts: ShortcutDefinition[] | undefined;
		extraShortcuts?: { keys: string[]; description: string }[];
	};
	Blocks: { icon: [] };
}

const ShortcutSection: TOC<ShortcutSectionSignature> = <template>
	<div class="space-y-3">
		<div class="flex items-center gap-2 font-semibold text-sm">
			{{yield to="icon"}}
			<span>{{@title}}</span>
		</div>
		<div class="grid grid-cols-1 md:grid-cols-2 gap-2">
			{{#each @shortcuts as |shortcut|}}
				<div class={{ROW_CLASS}}>
					<span
						class="text-sm"
					>{{shortcut.description}}</span>
					<div class="flex items-center gap-1">
						<kbd class={{KBD_CLASS}}>{{upper
								@firstKey
							}}</kbd>
						<ArrowRight
							class="h-3 w-3 text-muted-foreground"
						/>
						<kbd
							class={{KBD_CLASS}}
						>{{secondKey shortcut}}</kbd>
					</div>
				</div>
			{{/each}}
			{{#each @extraShortcuts as |extra|}}
				<div class={{ROW_CLASS}}>
					<span
						class="text-sm"
					>{{extra.description}}</span>
					<div class="flex items-center gap-1">
						{{#each extra.keys as |key|}}
							<kbd
								class={{KBD_CLASS}}
							>{{key}}</kbd>
						{{/each}}
					</div>
				</div>
			{{/each}}
		</div>
	</div>
</template>;

export default class KeyboardShortcutsReference extends Component {
	@service declare ui: UiService;
	@service('global-shortcuts') declare shortcuts: GlobalShortcutsService;

	setOpen = (open: boolean) => {
		this.ui.shortcutsOpen = open;
	};

	handleKeyDown = (event: KeyboardEvent) => {
		if (
			event.key === '/' &&
			this.shortcuts.singleKeyEnabled &&
			!shouldIgnoreShortcutKey(event)
		) {
			event.preventDefault();
			this.setOpen(true);
		}

		if (event.key === 'Escape' && this.ui.shortcutsOpen) {
			this.setOpen(false);
		}
	};

	<template>
		<span hidden {{onDocumentKeydown this.handleKeyDown}}></span>
		<Dialog
			@open={{this.ui.shortcutsOpen}}
			@onOpenChange={{this.setOpen}}
		>
			<DialogContent
				@class="max-w-3xl max-h-[80vh] overflow-y-auto"
			>
				<DialogHeader>
					<DialogTitle
						@class="flex items-center gap-2"
					>
						<Keyboard class="h-5 w-5" />
						{{t "shortcuts.title"}}
					</DialogTitle>
					<DialogDescription>
						{{t "shortcuts.description"}}
					</DialogDescription>
				</DialogHeader>

				<div
					class="flex items-start justify-between gap-4 border px-3 py-2"
				>
					<div class="space-y-1">
						<Label
							@for="single-key-shortcuts"
						>{{t
								"shortcuts.enabled"
							}}</Label>
						<p
							id="single-key-shortcuts-description"
							class="text-xs text-muted-foreground"
						>
							{{t
								"shortcuts.enabled-hint"
							}}
						</p>
					</div>
					<Switch
						@checked={{this.shortcuts.singleKeyEnabled}}
						@onCheckedChange={{this.shortcuts.setSingleKeyEnabled}}
						id="single-key-shortcuts"
						aria-describedby="single-key-shortcuts-description"
					/>
				</div>

				<div class="space-y-6 mt-4">
					<ShortcutSection
						@title={{t
							"shortcuts.section.create"
						}}
						@firstKey="N"
						@shortcuts={{SHORTCUT_REGISTRY.n}}
					>
						<:icon><Plus
								class="h-4 w-4"
							/></:icon>
					</ShortcutSection>

					<ShortcutSection
						@title={{t
							"shortcuts.section.open"
						}}
						@firstKey="O"
						@shortcuts={{SHORTCUT_REGISTRY.o}}
						@extraShortcuts={{OPEN_EXTRAS}}
					>
						<:icon><FolderOpen
								class="h-4 w-4"
							/></:icon>
					</ShortcutSection>

					<ShortcutSection
						@title={{t
							"shortcuts.section.goto"
						}}
						@firstKey="G"
						@shortcuts={{SHORTCUT_REGISTRY.g}}
					>
						<:icon><Navigation
								class="h-4 w-4"
							/></:icon>
					</ShortcutSection>

					<ShortcutSection
						@title={{t
							"shortcuts.section.view"
						}}
						@firstKey="V"
						@shortcuts={{SHORTCUT_REGISTRY.v}}
					>
						<:icon><Eye
								class="h-4 w-4"
							/></:icon>
					</ShortcutSection>
				</div>

				{{#if this.shortcuts.singleKeyEnabled}}
					<div
						class="mt-6 pt-4 border-t text-xs text-muted-foreground"
					>
						<p>
							<strong>{{t
									"shortcuts.tip"
								}}</strong>
							{{t "shortcuts.press"}}
							<kbd
								class="px-1.5 py-0.5 bg-muted border border-border rounded font-mono"
							>
								/
							</kbd>
							{{t
								"shortcuts.tip-after"
							}}
						</p>
					</div>
				{{/if}}
			</DialogContent>
		</Dialog>
	</template>
}
