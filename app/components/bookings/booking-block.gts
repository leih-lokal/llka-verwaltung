/**
 * Single booking visual block in the grid
 * Rendered as a direct CSS Grid child that spans multiple rows and optionally columns
 * Color is derived from the customer name for consistent per-person coloring.
 */

import { on } from '@ember/modifier';
import { htmlSafe } from '@ember/template';
import Component from '@glimmer/component';

import { BOOKING_STATUS_LABELS } from '@/lib/constants/statuses';
import { cn } from '@/lib/utils';
import { formatDate } from '@/lib/utils/formatting';
import { BookingStatus } from '@/types';

import type { BookingSlot } from '@/lib/utils/booking-grid';

import CircleCheckBig from '~icons/lucide/circle-check-big';
import PackageCheck from '~icons/lucide/package-check';
import TriangleAlert from '~icons/lucide/triangle-alert';

/** Soft pastel palette — bg, text, border */
const BLOCK_PALETTE = [
  {
    bg: 'hsl(210 80% 92%)',
    text: 'hsl(210 60% 28%)',
    border: 'hsl(210 60% 72%)',
  },
  {
    bg: 'hsl(340 70% 92%)',
    text: 'hsl(340 55% 30%)',
    border: 'hsl(340 55% 72%)',
  },
  {
    bg: 'hsl(160 60% 90%)',
    text: 'hsl(160 50% 25%)',
    border: 'hsl(160 50% 68%)',
  },
  { bg: 'hsl(40 80% 90%)', text: 'hsl(40 60% 28%)', border: 'hsl(40 60% 68%)' },
  {
    bg: 'hsl(270 60% 92%)',
    text: 'hsl(270 45% 30%)',
    border: 'hsl(270 45% 72%)',
  },
  { bg: 'hsl(15 75% 91%)', text: 'hsl(15 55% 28%)', border: 'hsl(15 55% 68%)' },
  {
    bg: 'hsl(190 65% 90%)',
    text: 'hsl(190 50% 25%)',
    border: 'hsl(190 50% 68%)',
  },
  { bg: 'hsl(90 50% 90%)', text: 'hsl(90 40% 25%)', border: 'hsl(90 40% 65%)' },
  {
    bg: 'hsl(320 55% 92%)',
    text: 'hsl(320 40% 30%)',
    border: 'hsl(320 40% 70%)',
  },
  { bg: 'hsl(50 70% 89%)', text: 'hsl(50 55% 26%)', border: 'hsl(50 55% 65%)' },
];

function hashToIndex(str: string): number {
  let hash = 0;
  for (let i = 0; i < str.length; i++) {
    hash = ((hash << 5) - hash + str.charCodeAt(i)) | 0;
  }
  return Math.abs(hash) % BLOCK_PALETTE.length;
}

/** Overdue bookings get a distinct red treatment regardless of customer */
const OVERDUE_COLORS = {
  bg: 'hsl(0 70% 94%)',
  text: 'hsl(0 65% 32%)',
  border: 'hsl(0 65% 70%)',
};

/** Active bookings: green left accent color */
const ACTIVE_ACCENT = 'hsl(142 60% 40%)';

/** Over-capacity bookings: red outline + warning icon on top of their colors */
const CONFLICT_COLOR = 'hsl(0 75% 45%)';

/** Returned bookings: muted grey treatment */
const RETURNED_COLORS = {
  bg: 'hsl(0 0% 94%)',
  text: 'hsl(0 0% 45%)',
  border: 'hsl(0 0% 80%)',
};
const RETURNED_ACCENT = 'hsl(0 0% 55%)';

const STAMP_STYLE = 'width: 22px; height: 22px; transform: rotate(-12deg);';

interface BookingBlockSignature {
  Args: {
    slot: BookingSlot;
    gridRowStart: number;
    gridRowEnd: number;
    gridColumnStart: number;
    gridColumnEnd: number;
    copyCount: number;
    onClick: (e: MouseEvent) => void;
  };
}

class BookingBlock extends Component<BookingBlockSignature> {
  get booking() {
    return this.args.slot.booking;
  }

  get status() {
    return this.booking.status;
  }

  get statusLabel() {
    return BOOKING_STATUS_LABELS[this.status] ?? this.status;
  }

  get isActive() {
    return this.status === BookingStatus.Active;
  }

  get isReturned() {
    return this.status === BookingStatus.Returned;
  }

  get colors() {
    return this.isReturned
      ? RETURNED_COLORS
      : this.status === BookingStatus.Overdue
        ? OVERDUE_COLORS
        : BLOCK_PALETTE[hashToIndex(this.booking.customer_name)];
  }

  get conflictLabel() {
    return this.args.slot.conflict ? 'Überbucht' : null;
  }

  get multipleCopies() {
    return this.args.copyCount > 1;
  }

  get customerLabel() {
    const customer = this.booking.expand?.customer;
    return customer ? `#${customer.iid}` : '★';
  }

  // Screen readers get what sighted users read from the column and rows
  get ariaLabel() {
    const { slot, copyCount } = this.args;
    return [
      `Buchung: ${this.booking.customer_name}`,
      this.booking.expand?.item?.name,
      `${formatDate(slot.startDate)} bis ${formatDate(slot.endDate)}`,
      this.statusLabel,
      copyCount > 1 ? `${copyCount} Exemplare` : null,
      this.conflictLabel,
    ]
      .filter(Boolean)
      .join(', ');
  }

  get title() {
    const { copyCount } = this.args;
    return `${this.booking.customer_name} — ${this.statusLabel}${copyCount > 1 ? ` (${copyCount}×)` : ''}${this.conflictLabel ? ` — ${this.conflictLabel}` : ''}`;
  }

  get style() {
    const { colors } = this;
    const a = this.args;
    const accent = this.isActive
      ? ACTIVE_ACCENT
      : this.isReturned
        ? RETURNED_ACCENT
        : null;
    return htmlSafe(
      [
        `grid-row: ${a.gridRowStart} / ${a.gridRowEnd}`,
        `grid-column: ${a.gridColumnStart} / ${a.gridColumnEnd}`,
        `background-color: ${colors.bg}`,
        `color: ${colors.text}`,
        `border-color: ${colors.border}`,
        accent && `border-left-width: 3px; border-left-color: ${accent}`,
        this.isReturned && 'opacity: 0.8',
        a.slot.conflict && `--conflict-color: ${CONFLICT_COLOR}`,
      ]
        .filter(Boolean)
        .join('; '),
    );
  }

  conflictIconStyle = htmlSafe(`color: ${CONFLICT_COLOR}`);
  // The React app sets the active stamp colour to `hsl(…)aa`, which browsers
  // drop, so that stamp has the block's text colour. Same for the copy badge.
  activeStampStyle = htmlSafe(STAMP_STYLE);
  returnedStampStyle = htmlSafe(`color: ${RETURNED_ACCENT}; ${STAMP_STYLE}`);

  <template>
    <button
      type="button"
      data-booking-block
      class={{cn
        "relative rounded-md shadow-sm border cursor-pointer hover:shadow-md transition-shadow text-left overflow-hidden px-1.5 py-0.5 mx-1"
        (if
          @slot.conflict
          "outline-2 outline-dashed -outline-offset-2 outline-(--conflict-color)"
        )
      }}
      style={{this.style}}
      title={{this.title}}
      aria-label={{this.ariaLabel}}
      {{on "click" @onClick}}
    >
      {{#if @slot.conflict}}
        <TriangleAlert
          aria-hidden="true"
          class="absolute top-0.5 right-0.5 h-3.5 w-3.5"
          style={{this.conflictIconStyle}}
        />
      {{/if}}
      <div class="text-[10px] opacity-75 truncate leading-tight">
        {{this.customerLabel}}
      </div>
      <div class="text-xs font-medium truncate leading-tight">
        {{this.booking.customer_name}}
      </div>
      <div class="text-[10px] opacity-75 truncate leading-tight">
        {{this.statusLabel}}
      </div>
      {{#if this.isActive}}
        <CircleCheckBig
          class="absolute top-4 left-4 [&_*]:[stroke-width:2.5]"
          style={{this.activeStampStyle}}
        />
      {{/if}}
      {{#if this.isReturned}}
        <PackageCheck
          class="absolute top-4 left-4 [&_*]:[stroke-width:2.5]"
          style={{this.returnedStampStyle}}
        />
      {{/if}}
      {{#if this.multipleCopies}}
        <span
          class="absolute bottom-4 right-4 text-sm font-black leading-none tracking-tight rounded-md px-1.5 py-1 border-2"
          style="transform: rotate(-12deg)"
        >
          {{@copyCount}}×
        </span>
      {{/if}}
    </button>
  </template>
}

export { BookingBlock };
