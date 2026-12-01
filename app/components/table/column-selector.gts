/**
 * Column visibility and order selector component with drag-and-drop
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { Button } from '@/components/ui/button';
import {
  DropdownMenu,
  DropdownMenuCheckboxItem,
  DropdownMenuContent,
  DropdownMenuLabel,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from '@/components/ui/dropdown-menu';
import type { ColumnConfig } from '@/lib/tables/column-configs';
import Columns from '~icons/lucide/columns-2';
import GripVertical from '~icons/lucide/grip-vertical';

export interface ColumnSelectorSignature {
  Args: {
    /** Available columns */
    columns: ColumnConfig[];
    /** Currently visible column IDs */
    visibleColumns: string[];
    /** Current column order (array of column IDs) */
    columnOrder: string[];
    onToggle: (columnId: string) => void;
    /** Reset visibility to defaults */
    onReset: () => void;
    /** Reset column order to defaults */
    onResetOrder: () => void;
    onReorderColumns: (startIndex: number, endIndex: number) => void;
    /** Number of hidden columns */
    hiddenCount?: number;
    verticalDividers?: boolean;
    onToggleVerticalDividers?: () => void;
  };
}

const INSTRUCTIONS_ID = 'column-selector-drag-instructions';

export class ColumnSelector extends Component<ColumnSelectorSignature> {
  /** Column being dragged with the pointer */
  @tracked draggedId: string | null = null;
  /** Column picked up with the keyboard, and where it started */
  @tracked keyboardDrag: { id: string; startIndex: number } | null = null;
  @tracked announcement = '';

  get rows() {
    const { columns, visibleColumns } = this.args;
    const byId = new Map(columns.map((col) => [col.id, col]));
    return this.args.columnOrder.flatMap((id) => {
      const column = byId.get(id);
      if (!column) return [];
      const isVisible = visibleColumns.includes(id);
      return [
        {
          column,
          isVisible,
          isLastVisible: visibleColumns.length === 1 && isVisible,
          isDragging: id === this.draggedId || id === this.keyboardDrag?.id,
          handleLabel: `Spalte ${column.label} verschieben`,
        },
      ];
    });
  }

  labelOf(id: string) {
    return this.args.columns.find((col) => col.id === id)?.label ?? id;
  }

  move(id: string, toId: string) {
    const order = this.args.columnOrder;
    this.args.onReorderColumns(order.indexOf(id), order.indexOf(toId));
  }

  dragStart = (id: string, event: DragEvent) => {
    this.draggedId = id;
    const row = (event.currentTarget as HTMLElement).parentElement;
    if (row && event.dataTransfer) {
      event.dataTransfer.effectAllowed = 'move';
      event.dataTransfer.setDragImage(row, 12, 12);
    }
  };

  dragOver = (event: DragEvent) => {
    if (this.draggedId) event.preventDefault();
  };

  drop = (overId: string, event: DragEvent) => {
    event.preventDefault();
    if (this.draggedId && this.draggedId !== overId) {
      this.move(this.draggedId, overId);
    }
    this.draggedId = null;
  };

  dragEnd = () => {
    this.draggedId = null;
  };

  handleKeydown = (id: string, event: KeyboardEvent) => {
    const order = this.args.columnOrder;
    const drag = this.keyboardDrag;

    if (event.key === ' ' || event.key === 'Enter') {
      event.preventDefault();
      if (drag) {
        this.keyboardDrag = null;
        this.announcement = `Spalte ${this.labelOf(id)} abgelegt.`;
      } else {
        this.keyboardDrag = { id, startIndex: order.indexOf(id) };
        this.announcement = `Spalte ${this.labelOf(id)} aufgenommen.`;
      }
    } else if (drag && event.key === 'Escape') {
      event.preventDefault();
      event.stopPropagation();
      this.args.onReorderColumns(order.indexOf(id), drag.startIndex);
      this.keyboardDrag = null;
      this.announcement = `Verschieben abgebrochen. Spalte ${this.labelOf(id)} bleibt an ihrem Platz.`;
    } else if (drag && (event.key === 'ArrowUp' || event.key === 'ArrowDown')) {
      event.preventDefault();
      const overId =
        order[order.indexOf(id) + (event.key === 'ArrowUp' ? -1 : 1)];
      if (!overId) return;
      this.move(id, overId);
      this.announcement = `Spalte ${this.labelOf(id)} ist jetzt bei ${this.labelOf(overId)}.`;
      const handle = event.currentTarget as HTMLElement;
      // The row is moved in the DOM, which drops the focus
      requestAnimationFrame(() => handle.focus());
    }
  };

  // Moving the row blurs the handle during render; the keydown handler
  // refocuses it in the frame before this check
  dropKeyboardDrag = () => {
    requestAnimationFrame(() => {
      if (!document.activeElement?.matches('[aria-roledescription]')) {
        this.keyboardDrag = null;
      }
    });
  };

  <template>
    <DropdownMenu>
      <DropdownMenuTrigger @asChild={{true}} as |trigger|>
        <Button
          @variant="outline"
          @size="sm"
          @class="h-10 gap-1.5"
          {{trigger.modifiers}}
        >
          <Columns class="h-4 w-4" />
          <span>Spalten</span>
          {{#if @hiddenCount}}
            <span
              class="ml-1 rounded bg-primary px-1.5 py-0.5 text-xs text-primary-foreground"
            >
              -{{@hiddenCount}}
            </span>
          {{/if}}
        </Button>
      </DropdownMenuTrigger>
      <DropdownMenuContent @align="end" @class="w-64">
        <DropdownMenuLabel>Spalten anpassen</DropdownMenuLabel>
        <DropdownMenuSeparator />
        {{#each this.rows key="column.id" as |row|}}
          <div
            class="flex items-center gap-2"
            style={{if row.isDragging "opacity: 0.5"}}
            {{on "dragover" this.dragOver}}
            {{on "drop" (fn this.drop row.column.id)}}
          >
            {{! template-lint-disable no-invalid-interactive }}
            <div
              role="button"
              tabindex="0"
              draggable="true"
              aria-roledescription="verschiebbar"
              aria-describedby={{INSTRUCTIONS_ID}}
              aria-label={{row.handleLabel}}
              class="cursor-grab active:cursor-grabbing p-1 hover:bg-muted rounded"
              {{on "dragstart" (fn this.dragStart row.column.id)}}
              {{on "dragend" this.dragEnd}}
              {{on "keydown" (fn this.handleKeydown row.column.id)}}
              {{on "blur" this.dropKeyboardDrag}}
            >
              <GripVertical class="h-4 w-4 text-muted-foreground" />
            </div>
            <DropdownMenuCheckboxItem
              @checked={{row.isVisible}}
              @onCheckedChange={{fn @onToggle row.column.id}}
              @class="flex-1"
              data-disabled={{if row.isLastVisible "true"}}
              aria-disabled={{if row.isLastVisible "true"}}
            >
              {{row.column.label}}
            </DropdownMenuCheckboxItem>
          </div>
        {{/each}}
        <div id={{INSTRUCTIONS_ID}} class="hidden">
          Zum Verschieben der Spalte Leertaste oder Enter drücken, mit den
          Pfeiltasten verschieben und mit Leertaste oder Enter ablegen. Escape
          bricht ab.
        </div>
        <div class="sr-only" role="status" aria-live="assertive">
          {{this.announcement}}
        </div>
        <DropdownMenuSeparator />
        {{#if @onToggleVerticalDividers}}
          <div class="px-2 py-1.5">
            <DropdownMenuCheckboxItem
              @checked={{@verticalDividers}}
              @onCheckedChange={{@onToggleVerticalDividers}}
            >
              Vertikale Trennlinien
            </DropdownMenuCheckboxItem>
          </div>
          <DropdownMenuSeparator />
        {{/if}}
        <div class="px-2 py-1.5 text-sm">
          <button
            type="button"
            class="w-full text-left hover:bg-muted rounded px-2 py-1.5 transition-colors"
            {{on "click" @onReset}}
          >
            Sichtbarkeit zurücksetzen
          </button>
          <button
            type="button"
            class="w-full text-left hover:bg-muted rounded px-2 py-1.5 transition-colors"
            {{on "click" @onResetOrder}}
          >
            Reihenfolge zurücksetzen
          </button>
        </div>
      </DropdownMenuContent>
    </DropdownMenu>
  </template>
}
