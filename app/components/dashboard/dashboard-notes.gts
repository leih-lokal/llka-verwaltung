/**
 * Dashboard notes section with markdown support and drag-and-drop reordering
 */
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { service } from '@ember/service';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { htmlSafe } from '@ember/template';
import { eq } from 'ember-truth-helpers';
import { t } from 'ember-intl';
import type Owner from '@ember/owner';
import { Button } from '@/components/ui/button';
import {
	Dialog,
	DialogContent,
	DialogFooter,
	DialogHeader,
	DialogTitle,
} from '@/components/ui/dialog';
import { Textarea } from '@/components/ui/textarea';
import { renderMarkdown } from '@/lib/dashboard/markdown';
import { translate } from '@/lib/i18n';
import { collections } from '@/lib/pocketbase/client';
import { subscribeRealtime } from '@/lib/pocketbase/realtime-subscription';
import { nextNoteOrderIndex } from '@/lib/utils/note-order';
import type ToastService from '@/services/toast';
import type { Note } from '@/types';
import GripVertical from '~icons/lucide/grip-vertical';
import Pencil from '~icons/lucide/pencil';
import Trash2 from '~icons/lucide/trash-2';

// 7 muted background colors for notes
const NOTE_COLORS = [
	{ value: '#fef9c3', name: 'yellow' },
	{ value: '#fecaca', name: 'red' },
	{ value: '#bfdbfe', name: 'blue' },
	{ value: '#bbf7d0', name: 'green' },
	{ value: '#e9d5ff', name: 'purple' },
	{ value: '#fed7aa', name: 'orange' },
	{ value: '#e5e5e5', name: 'gray' },
];

const colorLabel = (name: string) => translate(`dashboard.notes.color.${name}`);
const DEFAULT_COLOR = '#fef9c3';

const background = (color: string) =>
	// the colour is stored free text: only a hex value reaches the style
	htmlSafe(
		/^#[0-9a-f]{3,8}$/i.test(color)
			? `background-color: ${color}`
			: '',
	);

const markdown = (content: string) =>
	htmlSafe(
		renderMarkdown(
			content || translate('dashboard.notes.empty-note'),
		),
	);

const byOrderIndex = (a: Note, b: Note) => a.order_index - b.order_index;

const swatchClass = (selected: boolean) =>
	`w-10 h-10 rounded-md border-2 transition-all ${
		selected
			? 'border-primary scale-110'
			: 'border-transparent hover:scale-105'
	}`;

export interface DashboardNotesSignature {
	Args: {
		/** Receives the function that opens the "new note" dialog */
		onRequestAddNote?: (callback: () => void) => void;
	};
}

export class DashboardNotes extends Component<DashboardNotesSignature> {
	@service declare toast: ToastService;

	/** Notes ordered by order_index */
	@tracked loadedNotes: Note[] = [];
	@tracked loading = true;
	@tracked editingNote: Note | null = null;
	@tracked isDialogOpen = false;
	@tracked noteContent = '';
	@tracked noteColor = DEFAULT_COLOR;

	/** Note ids in their order during a drag; null when nothing is dragged */
	@tracked dragOrder: string[] | null = null;
	@tracked draggingId: string | null = null;
	/** True while the grip was picked up with the keyboard */
	@tracked keyboardDrag = false;

	constructor(owner: Owner, args: DashboardNotesSignature['Args']) {
		super(owner, args);
		args.onRequestAddNote?.(this.handleAddNote);
		void this.loadNotes();

		subscribeRealtime<Note>(this, 'note', {
			onCreated: (note) => {
				if (
					this.loadedNotes.some(
						(n) => n.id === note.id,
					)
				)
					return;
				this.loadedNotes = [
					...this.loadedNotes,
					note,
				].sort(byOrderIndex);
			},
			onUpdated: (note) => {
				this.loadedNotes = this.loadedNotes
					.map((n) =>
						n.id === note.id ? note : n,
					)
					.sort(byOrderIndex);
			},
			onDeleted: (note) => {
				this.loadedNotes = this.loadedNotes.filter(
					(n) => n.id !== note.id,
				);
			},
			onResubscribe: () => this.loadNotes(),
		});
	}

	private get gone() {
		return isDestroying(this) || isDestroyed(this);
	}

	get notes(): Note[] {
		const order = this.dragOrder;
		if (!order) return this.loadedNotes;
		return [...this.loadedNotes].sort(
			(a, b) => order.indexOf(a.id) - order.indexOf(b.id),
		);
	}

	loadNotes = async () => {
		try {
			this.loading = true;
			const result = await collections
				.notes()
				.getFullList<Note>({
					sort: 'order_index',
				});
			if (this.gone) return;
			this.loadedNotes = result;
		} catch (error) {
			if (this.gone) return;
			console.error('Failed to load notes:', error);
			this.toast.error(
				translate('dashboard.notes.load-error'),
			);
		} finally {
			if (!this.gone) this.loading = false;
		}
	};

	/** Stores the dragged order: order_index = position, for all notes */
	async saveOrder(newNotes: Note[]) {
		this.loadedNotes = newNotes;
		try {
			await Promise.all(
				newNotes.map((note, index) =>
					collections.notes().update(note.id, {
						order_index: index,
					}),
				),
			);
		} catch (error) {
			if (this.gone) return;
			console.error('Failed to update note order:', error);
			this.toast.error(
				translate('dashboard.notes.order-error'),
			);
			void this.loadNotes();
		}
	}

	moveDragged(toIndex: number) {
		const id = this.draggingId;
		const order = this.dragOrder;
		if (!id || !order) return;
		const fromIndex = order.indexOf(id);
		if (
			toIndex < 0 ||
			toIndex >= order.length ||
			toIndex === fromIndex
		)
			return;
		const next = order.filter((other) => other !== id);
		next.splice(toIndex, 0, id);
		this.dragOrder = next;
	}

	startDrag(id: string) {
		this.draggingId = id;
		this.dragOrder = this.notes.map((note) => note.id);
	}

	endDrag(commit: boolean) {
		const before = this.loadedNotes;
		const after = this.notes;
		if (
			commit &&
			after.some((note, index) => note !== before[index])
		) {
			void this.saveOrder(after);
		}
		this.draggingId = null;
		this.dragOrder = null;
		this.keyboardDrag = false;
	}

	handleDragStart = (note: Note, event: DragEvent) => {
		const wrapper = (event.currentTarget as HTMLElement).closest(
			'[data-note-id]',
		);
		if (event.dataTransfer) {
			event.dataTransfer.effectAllowed = 'move';
			event.dataTransfer.setData('text/plain', note.id);
			if (wrapper)
				event.dataTransfer.setDragImage(
					wrapper,
					16,
					16,
				);
		}
		this.startDrag(note.id);
	};

	handleDragOver = (note: Note, event: DragEvent) => {
		if (!this.draggingId || this.keyboardDrag) return;
		event.preventDefault();
		if (note.id !== this.draggingId) {
			this.moveDragged(
				this.dragOrder?.indexOf(note.id) ?? -1,
			);
		}
	};

	handleDrop = (event: DragEvent) => {
		if (!this.draggingId) return;
		event.preventDefault();
		this.endDrag(true);
	};

	handleDragEnd = () => {
		// a drop has already committed; this is the cancelled drag
		if (this.draggingId && !this.keyboardDrag) this.endDrag(false);
	};

	// Space/Enter picks the note up and drops it, arrow keys move it,
	// Escape cancels (the keyboard scheme of dnd-kit in the React app)
	handleGripKeydown = (note: Note, event: KeyboardEvent) => {
		const grabbed =
			this.keyboardDrag && this.draggingId === note.id;

		if (event.key === ' ' || event.key === 'Enter') {
			event.preventDefault();
			if (grabbed) {
				this.endDrag(true);
			} else {
				this.startDrag(note.id);
				this.keyboardDrag = true;
			}
		} else if (grabbed && event.key === 'Escape') {
			event.preventDefault();
			event.stopPropagation();
			this.endDrag(false);
		} else if (
			grabbed &&
			(event.key === 'ArrowUp' || event.key === 'ArrowDown')
		) {
			event.preventDefault();
			const index = this.dragOrder?.indexOf(note.id) ?? 0;
			this.moveDragged(
				index + (event.key === 'ArrowUp' ? -1 : 1),
			);
			// the moved DOM node loses focus
			const grip = event.currentTarget as HTMLElement;
			requestAnimationFrame(() => grip.focus());
		}
	};

	handleGripBlur = (note: Note) => {
		// focus returns one frame after a keyboard move; a real blur drops the note
		requestAnimationFrame(() => {
			const focused =
				document.activeElement?.closest(
					'[data-note-id]',
				);
			if (
				this.keyboardDrag &&
				this.draggingId === note.id &&
				focused?.getAttribute('data-note-id') !==
					note.id
			) {
				this.endDrag(true);
			}
		});
	};

	handleAddNote = () => {
		this.editingNote = null;
		this.noteContent = '';
		this.noteColor = DEFAULT_COLOR;
		this.isDialogOpen = true;
	};

	handleEditNote = (note: Note) => {
		this.editingNote = note;
		this.noteContent = note.content;
		this.noteColor = note.background_color;
		this.isDialogOpen = true;
	};

	handleSaveNote = async () => {
		try {
			const editingNote = this.editingNote;
			const data = {
				content: this.noteContent,
				background_color: this.noteColor,
				order_index: editingNote
					? editingNote.order_index
					: nextNoteOrderIndex(this.loadedNotes),
			};

			if (editingNote) {
				await collections
					.notes()
					.update(editingNote.id, data);
				if (this.gone) return;
				this.toast.success(
					translate('dashboard.notes.updated'),
				);
			} else {
				await collections.notes().create(data);
				if (this.gone) return;
				this.toast.success(
					translate('dashboard.notes.created'),
				);
			}

			this.isDialogOpen = false;
			void this.loadNotes();
		} catch (error) {
			if (this.gone) return;
			console.error('Failed to save note:', error);
			this.toast.error(
				translate('dashboard.notes.save-error'),
			);
		}
	};

	handleDeleteNote = async (id: string) => {
		if (!confirm(translate('dashboard.notes.confirm-delete')))
			return;

		try {
			await collections.notes().delete(id);
			if (this.gone) return;
			this.toast.success(
				translate('dashboard.notes.deleted'),
			);
			void this.loadNotes();
		} catch (error) {
			if (this.gone) return;
			console.error('Failed to delete note:', error);
			this.toast.error(
				translate('dashboard.notes.delete-error'),
			);
		}
	};

	setDialogOpen = (open: boolean) => {
		this.isDialogOpen = open;
	};

	closeDialog = () => {
		this.isDialogOpen = false;
	};

	setContent = (event: Event) => {
		this.noteContent = (event.target as HTMLTextAreaElement).value;
	};

	setColor = (color: string) => {
		this.noteColor = color;
	};

	isGrabbed = (note: Note) =>
		this.keyboardDrag && this.draggingId === note.id
			? 'true'
			: 'false';

	<template>
		{{#if this.loading}}
			<p class="text-sm text-muted-foreground">{{t
					"dashboard.loading"
				}}</p>
		{{else if (eq this.notes.length 0)}}
			<p class="text-sm text-muted-foreground">
				{{t "dashboard.notes.empty"}}
			</p>
		{{else}}
			<div class="space-y-3">
				{{#each this.notes key="id" as |note|}}
					<div
						data-note-id={{note.id}}
						class={{if
							(eq
								this.draggingId
								note.id
							)
							"opacity-50"
						}}
						{{on
							"dragover"
							(fn
								this.handleDragOver
								note
							)
						}}
						{{on "drop" this.handleDrop}}
					>
						<div
							class="group relative rounded-lg p-4 shadow-md hover:shadow-lg transition-all"
							style={{background
								note.background_color
							}}
						>
							<button
								type="button"
								draggable="true"
								class="absolute top-2 left-2 cursor-grab active:cursor-grabbing rounded opacity-0 group-hover:opacity-100 group-focus-within:opacity-100 transition-opacity outline-none focus-visible:ring-ring/50 focus-visible:ring-[3px]"
								aria-label={{t
									"dashboard.notes.move"
								}}
								aria-roledescription="sortable"
								aria-pressed={{this.isGrabbed
									note
								}}
								{{on
									"dragstart"
									(fn
										this.handleDragStart
										note
									)
								}}
								{{on
									"dragend"
									this.handleDragEnd
								}}
								{{on
									"keydown"
									(fn
										this.handleGripKeydown
										note
									)
								}}
								{{on
									"blur"
									(fn
										this.handleGripBlur
										note
									)
								}}
							>
								<GripVertical
									class="h-4 w-4 text-muted-foreground"
								/>
							</button>
							<div
								class="pl-6 pr-16 min-h-[60px]"
							>
								<div
									class="markdown-prose"
								>{{markdown
										note.content
									}}</div>
							</div>
							<div
								class="absolute top-2 right-2 flex gap-1 opacity-0 group-hover:opacity-100 group-focus-within:opacity-100 transition-opacity"
							>
								<Button
									@size="icon"
									@variant="ghost"
									@class="h-7 w-7 hover:bg-black/10"
									aria-label={{t
										"dashboard.notes.edit"
									}}
									{{on
										"click"
										(fn
											this.handleEditNote
											note
										)
									}}
								>
									<Pencil
										class="h-3 w-3"
									/>
								</Button>
								<Button
									@size="icon"
									@variant="ghost"
									@class="h-7 w-7 hover:bg-black/10"
									aria-label={{t
										"dashboard.notes.delete"
									}}
									{{on
										"click"
										(fn
											this.handleDeleteNote
											note.id
										)
									}}
								>
									<Trash2
										class="h-3 w-3"
									/>
								</Button>
							</div>
						</div>
					</div>
				{{/each}}
			</div>
		{{/if}}

		<Dialog
			@open={{this.isDialogOpen}}
			@onOpenChange={{this.setDialogOpen}}
		>
			<DialogContent @class="max-w-2xl">
				<DialogHeader>
					<DialogTitle>
						{{if
							this.editingNote
							(t
								"dashboard.notes.edit"
							)
							(t
								"dashboard.notes.new"
							)
						}}
					</DialogTitle>
				</DialogHeader>
				<div class="space-y-4">
					<div>
						<label
							class="text-sm font-medium mb-2 block"
							for="dashboard-note-content"
						>
							{{t
								"dashboard.notes.content"
							}}
						</label>
						<Textarea
							id="dashboard-note-content"
							value={{this.noteContent}}
							placeholder={{t
								"dashboard.notes.placeholder"
							}}
							@class="min-h-[200px] font-mono text-sm"
							{{on
								"input"
								this.setContent
							}}
						/>
					</div>
					<div>
						<span
							class="text-sm font-medium mb-2 block"
						>
							{{t
								"dashboard.notes.background"
							}}
						</span>
						<div class="flex gap-2">
							{{#each
								NOTE_COLORS
								key="value"
								as |color|
							}}
								<button
									type="button"
									class={{swatchClass
										(eq
											this.noteColor
											color.value
										)
									}}
									style={{background
										color.value
									}}
									title={{colorLabel
										color.name
									}}
									{{on
										"click"
										(fn
											this.setColor
											color.value
										)
									}}
								></button>
							{{/each}}
						</div>
					</div>
					<div>
						<span
							class="text-sm font-medium mb-2 block"
						>
							{{t
								"dashboard.notes.preview"
							}}
						</span>
						<div
							class="rounded-lg p-4 border min-h-[100px]"
							style={{background
								this.noteColor
							}}
						>
							<div
								class="markdown-prose"
							>{{markdown
									this.noteContent
								}}</div>
						</div>
					</div>
				</div>
				<DialogFooter>
					<Button
						@variant="outline"
						{{on "click" this.closeDialog}}
					>
						{{t "common.cancel"}}
					</Button>
					<Button
						{{on
							"click"
							this.handleSaveNote
						}}
					>{{t "common.save"}}</Button>
				</DialogFooter>
			</DialogContent>
		</Dialog>
	</template>
}
