/**
 * CSS Grid rendering: date rows × item columns
 * Handles drag interaction for creating bookings and renders booking blocks.
 *
 * Booking blocks are rendered as direct grid children with explicit
 * gridRow / gridColumn so they natively span multiple date rows.
 *
 * Multi-copy items get dynamic lane columns (based on concurrent booking
 * groups) plus a narrow "+" column for creating new bookings.
 * Drag is single-column (vertical date range only); quantity is set via picker.
 */

import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import { service } from '@ember/service';
import { htmlSafe } from '@ember/template';
import Component from '@glimmer/component';
import { cached, tracked } from '@glimmer/tracking';

import { FormattedId } from '@/components/ui/formatted-id';
import { cn } from '@/lib/utils';
import { getBookingSpan, getClosedWeekdays } from '@/lib/utils/booking-grid';

import { BookingBlock } from './booking-block';

import type {
  BookingSlot,
  GridDate,
  ItemColumn,
} from '@/lib/utils/booking-grid';
import type SettingsService from '@/services/settings';
import type { BookingExpanded } from '@/types';

interface DragState {
  /** Index into `columns` array where drag started (locked for the duration) */
  startColIndex: number;
  startDateIndex: number;
  endDateIndex: number;
}

interface MergedBlock {
  key: string;
  slot: BookingSlot;
  gridRowStart: number;
  gridRowEnd: number;
  gridColumnStart: number;
  gridColumnEnd: number;
  copyCount: number;
}

interface GridRow {
  dateIndex: number;
  label: string;
  labelClass: string;
  labelStyle: ReturnType<typeof htmlSafe>;
  closed: boolean;
  isOverflow: boolean;
  cells: {
    colIndex: number;
    isPlusColumn: boolean;
    style: ReturnType<typeof htmlSafe>;
  }[];
}

interface BookingGridSignature {
  Args: {
    dates: GridDate[];
    columns: ItemColumn[];
    bookingSlots: BookingSlot[];
    onCreateBooking: (
      columnKeys: string[],
      startDate: Date,
      endDate: Date,
      mousePosition: { x: number; y: number },
    ) => void;
    onBookingClick: (
      booking: BookingExpanded,
      position: { x: number; y: number },
    ) => void;
  };
}

const DAY_NAMES = ['So', 'Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa'];

function formatGridDate(date: Date): string {
  const day = DAY_NAMES[date.getDay()];
  const dd = String(date.getDate()).padStart(2, '0');
  const mm = String(date.getMonth() + 1).padStart(2, '0');
  return `${day} ${dd}.${mm}.`;
}

function isSameDay(a: Date, b: Date): boolean {
  return (
    a.getFullYear() === b.getFullYear() &&
    a.getMonth() === b.getMonth() &&
    a.getDate() === b.getDate()
  );
}

// Grid column index: columns array index + 2 (col 1 = date labels, 1-indexed)
const gridColIndex = (arrIndex: number) => arrIndex + 2;

const HEADER_CLASS =
  'sticky top-0 z-20 bg-background border-b p-2 text-center text-xs font-semibold truncate flex items-center justify-center gap-1.5';

class BookingGrid extends Component<BookingGridSignature> {
  @tracked dragState: DragState | null = null;
  mousePosition = { x: 0, y: 0 };
  today = new Date();
  @service declare settings: SettingsService;

  // Days without opening hours are shaded; the defaults apply while the
  // settings service has no opening hours
  @cached
  get closedWeekdays() {
    const source = this.settings as unknown as {
      opening_hours?: unknown;
      settings?: { opening_hours?: unknown };
    };
    return getClosedWeekdays(
      source.settings?.opening_hours ?? source.opening_hours,
    );
  }

  @cached
  get columnKeyToIndex() {
    return new Map(this.args.columns.map((col, i) => [col.key, i]));
  }

  get firstMainIndex() {
    return this.args.dates.findIndex((d) => !d.isOverflow);
  }

  get lastMainIndex() {
    return this.args.dates.findLastIndex((d) => !d.isOverflow);
  }

  get gridStyle() {
    // Per-column widths: narrow for plus columns, regular for data/single columns
    const colWidths = this.args.columns
      .map((c) => (c.isPlusColumn ? '40px' : 'minmax(140px, 1fr)'))
      .join(' ');
    return htmlSafe(
      `grid-template-columns: auto ${colWidths}; grid-template-rows: auto repeat(${this.args.dates.length}, 36px);`,
    );
  }

  /** Adjacent columns grouped by item, for spanning headers */
  @cached
  get itemGroups() {
    const { columns } = this.args;
    const groups = [];
    let i = 0;
    while (i < columns.length) {
      const item = columns[i].item;
      const startIndex = i;
      while (i + 1 < columns.length && columns[i + 1].item.id === item.id) {
        i++;
      }
      const isMultiCopy = Math.max(1, item.copies) > 1;
      // Multi-copy: the header spans the data columns, the last column is the plus column
      const dataEnd = isMultiCopy ? i - 1 : i;
      groups.push({
        id: item.id,
        item,
        isMultiCopy,
        title: isMultiCopy ? `${item.name} (${item.copies}×)` : item.name,
        headerStyle: htmlSafe(
          `grid-column: ${gridColIndex(startIndex)} / ${gridColIndex(dataEnd) + 1}`,
        ),
        plusStyle: htmlSafe(`grid-column: ${gridColIndex(i)}`),
      });
      i++;
    }
    return groups;
  }

  @cached
  get rows(): GridRow[] {
    const { firstMainIndex, lastMainIndex } = this;
    return this.args.dates.map(({ date, isOverflow }, dateIndex) => {
      const closed = this.closedWeekdays.has(date.getDay());
      const gridRow = dateIndex + 2;
      return {
        dateIndex,
        label: formatGridDate(date),
        labelClass: cn(
          'sticky left-0 z-10 border-b border-r px-3 py-1 text-xs font-mono whitespace-nowrap flex items-center bg-background',
          closed && 'bg-muted',
          isOverflow && 'bg-muted/50 text-muted-foreground',
          isSameDay(date, this.today) &&
            !isOverflow &&
            'border-l-2 border-l-primary font-bold',
          dateIndex === firstMainIndex && 'border-t-2 border-t-primary/30',
          dateIndex === lastMainIndex && 'border-b-2 border-b-primary/30',
        ),
        labelStyle: htmlSafe(`grid-row: ${gridRow}; grid-column: 1`),
        closed,
        isOverflow,
        cells: this.args.columns.map((col, colIndex) => ({
          colIndex,
          isPlusColumn: col.isPlusColumn,
          style: htmlSafe(
            `grid-row: ${gridRow}; grid-column: ${gridColIndex(colIndex)}`,
          ),
        })),
      };
    });
  }

  cellClass = (row: GridRow, colIndex: number) =>
    cn(
      'border-b border-r cursor-crosshair',
      row.closed && 'bg-muted',
      row.isOverflow && 'bg-muted/50',
      this.isDragSelected(colIndex, row.dateIndex) && 'bg-primary/20',
      row.dateIndex === this.firstMainIndex && 'border-t-2 border-t-primary/30',
      row.dateIndex === this.lastMainIndex && 'border-b-2 border-b-primary/30',
    );

  isDragSelected(colIndex: number, dateIndex: number): boolean {
    const drag = this.dragState;
    if (!drag || colIndex !== drag.startColIndex) return false;
    const minDate = Math.min(drag.startDateIndex, drag.endDateIndex);
    const maxDate = Math.max(drag.startDateIndex, drag.endDateIndex);
    return dateIndex >= minDate && dateIndex <= maxDate;
  }

  // Merge booking slots that share (item, customer_name, start_date, end_date)
  // into single blocks. For multi-copy items all records in a group share one
  // column, so same-index entries merge with copyCount = record count.
  @cached
  get mergedBlocks(): MergedBlock[] {
    const groupKey = (s: BookingSlot) =>
      `${s.booking.item}|${s.booking.customer_name}|${s.booking.start_date}|${s.booking.end_date}`;

    const groups = new Map<string, { slot: BookingSlot; colIndex: number }[]>();
    for (const slot of this.args.bookingSlots) {
      const colIndex = this.columnKeyToIndex.get(slot.columnKey);
      if (colIndex === undefined) continue;
      const k = groupKey(slot);
      const entries = groups.get(k) || [];
      entries.push({ slot, colIndex });
      groups.set(k, entries);
    }

    const blocks: MergedBlock[] = [];

    for (const entries of groups.values()) {
      entries.sort((a, b) => a.colIndex - b.colIndex);

      // Find runs of adjacent or same-index columns (same-index = multi-copy group)
      let runStart = 0;
      for (let i = 1; i <= entries.length; i++) {
        const isEnd =
          i === entries.length ||
          (entries[i].colIndex !== entries[i - 1].colIndex + 1 &&
            entries[i].colIndex !== entries[i - 1].colIndex);
        if (isEnd) {
          const run = entries.slice(runStart, i);
          const firstSlot = run[0].slot;
          const span = getBookingSpan(firstSlot, this.args.dates);
          if (span) {
            blocks.push({
              key: run.map((r) => r.slot.booking.id).join('+'),
              slot: firstSlot,
              gridRowStart: span.startRow,
              gridRowEnd: span.endRow,
              gridColumnStart: gridColIndex(run[0].colIndex),
              gridColumnEnd: gridColIndex(run[run.length - 1].colIndex) + 1,
              copyCount: run.length,
            });
          }
          runStart = i;
        }
      }
    }

    return blocks;
  }

  handleMouseDown = (colIndex: number, dateIndex: number, e: MouseEvent) => {
    if (e.button !== 0) return;
    if ((e.target as HTMLElement).closest('[data-booking-block]')) return;

    this.dragState = {
      startColIndex: colIndex,
      startDateIndex: dateIndex,
      endDateIndex: dateIndex,
    };
    e.preventDefault();
  };

  handleMouseMove = (dateIndex: number, e: MouseEvent) => {
    this.mousePosition = { x: e.clientX, y: e.clientY };
    if (!this.dragState || this.dragState.endDateIndex === dateIndex) return;
    this.dragState = { ...this.dragState, endDateIndex: dateIndex };
  };

  handleMouseUp = () => {
    if (!this.dragState) return;

    const { startColIndex, startDateIndex, endDateIndex } = this.dragState;
    const minDate = Math.min(startDateIndex, endDateIndex);
    const maxDate = Math.max(startDateIndex, endDateIndex);
    const { dates, columns } = this.args;

    this.dragState = null;

    // Require at least 2 days for a booking
    if (minDate === maxDate) return;

    if (dates[minDate] && dates[maxDate]) {
      this.args.onCreateBooking(
        [columns[startColIndex].key],
        dates[minDate].date,
        dates[maxDate].date,
        this.mousePosition,
      );
    }
  };

  handleMouseLeave = () => {
    this.dragState = null;
  };

  handleBlockClick = (block: MergedBlock, e: MouseEvent) => {
    this.args.onBookingClick(block.slot.booking, {
      x: e.clientX,
      y: e.clientY,
    });
  };

  <template>
    {{#if @columns.length}}
      <div
        class="flex-1 overflow-auto select-none"
        {{on "mouseup" this.handleMouseUp}}
        {{on "mouseleave" this.handleMouseLeave}}
      >
        <div class="grid min-w-max" style={{this.gridStyle}}>
          <div
            class="sticky left-0 top-0 z-30 bg-background border-b border-r p-2"
          ></div>

          {{#each this.itemGroups key="id" as |group|}}
            <div
              class={{HEADER_CLASS}}
              style={{group.headerStyle}}
              title={{group.title}}
            >
              <FormattedId @id={{group.item.iid}} @size="sm" />
              {{group.item.name}}
              {{#if group.isMultiCopy}}
                <span class="text-muted-foreground font-normal">
                  ({{group.item.copies}}×)
                </span>
              {{/if}}
            </div>
            {{#if group.isMultiCopy}}
              <div
                class="sticky top-0 z-20 bg-background border-b p-1 text-center font-bold flex items-center justify-center"
                style={{group.plusStyle}}
                title="Neue Buchung erstellen"
              >
                +
              </div>
            {{/if}}
          {{/each}}

          {{#each this.rows key="dateIndex" as |row|}}
            <div class={{row.labelClass}} style={{row.labelStyle}}>
              {{row.label}}
            </div>

            {{#each row.cells key="colIndex" as |cell|}}
              <div
                class={{this.cellClass row cell.colIndex}}
                style={{cell.style}}
                {{on
                  "mousedown"
                  (fn this.handleMouseDown cell.colIndex row.dateIndex)
                }}
                {{on "mousemove" (fn this.handleMouseMove row.dateIndex)}}
              >
                {{#if cell.isPlusColumn}}
                  <span
                    class="flex items-center justify-center h-full text-muted-foreground/25 font-bold text-sm select-none"
                  >
                    +
                  </span>
                {{/if}}
              </div>
            {{/each}}
          {{/each}}

          {{#each this.mergedBlocks key="key" as |block|}}
            <BookingBlock
              @slot={{block.slot}}
              @gridRowStart={{block.gridRowStart}}
              @gridRowEnd={{block.gridRowEnd}}
              @gridColumnStart={{block.gridColumnStart}}
              @gridColumnEnd={{block.gridColumnEnd}}
              @copyCount={{block.copyCount}}
              @onClick={{fn this.handleBlockClick block}}
            />
          {{/each}}
        </div>
      </div>
    {{else}}
      <div
        class="flex-1 flex items-center justify-center text-muted-foreground p-8"
      >
        <div class="text-center">
          <p class="text-lg font-medium">Keine geschützten Gegenstände</p>
          <p class="text-sm mt-1">
            Markiere Gegenstände als "geschützt" um sie hier zu verwalten.
          </p>
        </div>
      </div>
    {{/if}}
  </template>
}

export { BookingGrid };
