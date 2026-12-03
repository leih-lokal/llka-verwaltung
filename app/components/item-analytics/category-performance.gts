/**
 * Category Performance
 * Charts showing rental distribution and performance by category, as inline
 * SVG laid out like the recharts charts of the React app
 */
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { on } from '@ember/modifier';
import { htmlSafe } from '@ember/template';
import { modifier } from 'ember-modifier';
import { t } from 'ember-intl';
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card';
import { getCategoryLabel } from '@/lib/constants/categories';
import {
  niceTicks,
  pieSlices,
  polarToCartesian,
  topRoundedBar,
} from '@/lib/item-analytics/chart-geometry';
import type { AggregateAnalytics } from '@/lib/utils/item-stats';
import BarChart3Icon from '~icons/lucide/chart-column';
import PieChartIcon from '~icons/lucide/chart-pie';

// Colors for chart segments
const COLORS = [
  '#3b82f6', // blue
  '#10b981', // green
  '#f59e0b', // amber
  '#ef4444', // red
  '#8b5cf6', // purple
  '#ec4899', // pink
  '#06b6d4', // cyan
  '#84cc16', // lime
];

const BAR_COLOR = '#3b82f6';
const AXIS_COLOR = '#666';
const HEIGHT = 300;
// recharts: margin 5, y axis 60 wide, x axis 80 high, legend row below
const MARGIN = 5;
const Y_AXIS_WIDTH = 60;
const X_AXIS_HEIGHT = 80;
const LEGEND_HEIGHT = 24;
const PLOT_TOP = MARGIN;
const PLOT_BOTTOM = HEIGHT - MARGIN - LEGEND_HEIGHT - X_AXIS_HEIGHT;
const PLOT_LEFT = MARGIN + Y_AXIS_WIDTH;
const PIE_RADIUS = 80;
// recharts Pie label offset beyond the outer radius
const PIE_LABEL_OFFSET = 20;

const add = (a: number, b: number) => a + b;
const sub = (a: number, b: number) => a - b;

const measureWidth = modifier(
  (element: HTMLElement, [setWidth]: [(width: number) => void]) => {
    const observer = new ResizeObserver(([entry]) => {
      setWidth(Math.round(entry?.contentRect.width ?? 0));
    });
    observer.observe(element);
    return () => observer.disconnect();
  },
);

// recharts default tooltip: 10px from the pointer, flipped at the edges
function tooltipStyle(x: number, y: number, width: number) {
  const side =
    x > width / 2 ? `right: ${width - x + 10}px` : `left: ${x + 10}px`;
  return htmlSafe(`${side}; top: ${y + 10}px`);
}

interface PointerPosition {
  x: number;
  y: number;
}

function pointerIn(event: PointerEvent): PointerPosition {
  const box = (event.currentTarget as Element).getBoundingClientRect();
  return { x: event.clientX - box.left, y: event.clientY - box.top };
}

export interface CategoryPerformanceSignature {
  Args: {
    /** Aggregate figures over all items */
    analytics: AggregateAnalytics;
  };
}

export class CategoryPerformance extends Component<CategoryPerformanceSignature> {
  @tracked barWidth = 0;
  @tracked pieWidth = 0;
  @tracked barHover: (PointerPosition & { index: number }) | null = null;
  @tracked pieHover: (PointerPosition & { index: number }) | null = null;

  setBarWidth = (width: number) => (this.barWidth = width);
  setPieWidth = (width: number) => (this.pieWidth = width);

  get rentalData() {
    const { category_rentals, category_items } = this.args.analytics;
    return Object.entries(category_rentals)
      .map(([category, count]) => ({
        category: getCategoryLabel(category),
        rentals: count,
        items: category_items[category] || 0,
      }))
      .sort((a, b) => b.rentals - a.rentals);
  }

  get pieData() {
    const { category_rentals, category_items } = this.args.analytics;
    return Object.entries(category_items)
      .map(([category, count]) => ({
        name: getCategoryLabel(category),
        value: count,
        rentals: category_rentals[category] || 0,
      }))
      .sort((a, b) => b.value - a.value);
  }

  // Bar chart

  get plotRight() {
    return this.barWidth - MARGIN;
  }

  get bandSize() {
    const count = this.rentalData.length;
    return count > 0 ? (this.plotRight - PLOT_LEFT) / count : 0;
  }

  get yTicks() {
    const ticks = niceTicks(
      Math.max(0, ...this.rentalData.map((d) => d.rentals)),
    );
    const top = ticks[ticks.length - 1] || 1;
    return ticks.map((value) => ({
      value,
      y: PLOT_BOTTOM - (value / top) * (PLOT_BOTTOM - PLOT_TOP),
    }));
  }

  get bars() {
    const ticks = this.yTicks;
    const top = ticks[ticks.length - 1]?.value || 1;
    const band = this.bandSize;
    return this.rentalData.map((row, index) => {
      const start = PLOT_LEFT + band * index;
      const center = start + band / 2;
      const height = (row.rentals / top) * (PLOT_BOTTOM - PLOT_TOP);
      const labelY = PLOT_BOTTOM + 8;
      return {
        ...row,
        start,
        center,
        path: topRoundedBar(
          start + band * 0.1,
          PLOT_BOTTOM - height,
          band * 0.8,
          height,
          4,
        ),
        labelY,
        labelTransform: `rotate(-45, ${center}, ${labelY})`,
      };
    });
  }

  get barTooltip() {
    const hover = this.barHover;
    const bar = hover ? this.bars[hover.index] : undefined;
    if (!hover || !bar) return null;
    return {
      ...bar,
      style: tooltipStyle(hover.x, hover.y, this.barWidth),
    };
  }

  handleBarPointerMove = (event: PointerEvent) => {
    const { x, y } = pointerIn(event);
    const count = this.rentalData.length;
    if (
      count === 0 ||
      x < PLOT_LEFT ||
      x > this.plotRight ||
      y < PLOT_TOP ||
      y > PLOT_BOTTOM
    ) {
      this.barHover = null;
      return;
    }
    const index = Math.min(
      count - 1,
      Math.floor((x - PLOT_LEFT) / this.bandSize),
    );
    this.barHover = { x, y, index };
  };

  handleBarPointerLeave = () => (this.barHover = null);

  // Pie chart

  get pieCenter() {
    return { x: this.pieWidth / 2, y: HEIGHT / 2 };
  }

  get slices() {
    const { x: cx, y: cy } = this.pieCenter;
    const slices = pieSlices(
      this.pieData.map((d) => d.value),
      cx,
      cy,
      PIE_RADIUS,
    );
    return this.pieData.map((entry, index) => {
      const slice = slices[index];
      const label = polarToCartesian(
        cx,
        cy,
        PIE_RADIUS + PIE_LABEL_OFFSET,
        slice.midAngle,
      );
      return {
        ...entry,
        path: slice.path,
        color: COLORS[index % COLORS.length],
        labelX: label.x,
        labelY: label.y,
        labelAnchor: label.x > cx ? 'start' : label.x < cx ? 'end' : 'middle',
        label: `${entry.name} ${(slice.percent * 100).toFixed(0)}%`,
      };
    });
  }

  get pieTooltip() {
    const hover = this.pieHover;
    const slice = hover ? this.slices[hover.index] : undefined;
    if (!hover || !slice) return null;
    return {
      ...slice,
      textStyle: htmlSafe(`color: ${slice.color}`),
      style: tooltipStyle(hover.x, hover.y, this.pieWidth),
    };
  }

  handlePiePointerMove = (index: number, event: PointerEvent) => {
    const box = (
      event.currentTarget as SVGElement
    ).ownerSVGElement?.getBoundingClientRect();
    if (!box) return;
    this.pieHover = {
      x: event.clientX - box.left,
      y: event.clientY - box.top,
      index,
    };
  };

  handlePiePointerLeave = () => (this.pieHover = null);

  pieMove = (index: number) => (event: PointerEvent) =>
    this.handlePiePointerMove(index, event);

  <template>
    <div class="grid gap-6 md:grid-cols-2">
      <Card>
        <CardHeader>
          <CardTitle @class="flex items-center gap-2">
            <BarChart3Icon class="h-5 w-5" />
            <span>{{t "item-analytics.categories.rentals-title"}}</span>
          </CardTitle>
          <CardDescription>
            {{t "item-analytics.categories.rentals-description"}}
          </CardDescription>
        </CardHeader>
        <CardContent>
          {{#if this.rentalData.length}}
            <div
              class="relative h-[300px] w-full"
              {{measureWidth this.setBarWidth}}
            >
              {{#if this.barWidth}}
                <svg
                  width={{this.barWidth}}
                  height={{HEIGHT}}
                  viewBox="0 0 {{this.barWidth}} {{HEIGHT}}"
                  role="img"
                  aria-label={{t "item-analytics.categories.rentals-title"}}
                  {{on "pointermove" this.handleBarPointerMove}}
                  {{on "pointerleave" this.handleBarPointerLeave}}
                >
                  <g class="stroke-muted" stroke-dasharray="3 3" fill="none">
                    {{#each this.yTicks as |tick|}}
                      <line
                        x1={{PLOT_LEFT}}
                        x2={{this.plotRight}}
                        y1={{tick.y}}
                        y2={{tick.y}}
                      />
                    {{/each}}
                    {{#each this.bars as |bar|}}
                      <line
                        x1={{bar.center}}
                        x2={{bar.center}}
                        y1={{PLOT_TOP}}
                        y2={{PLOT_BOTTOM}}
                      />
                    {{/each}}
                  </g>

                  {{#if this.barTooltip}}
                    <rect
                      x={{this.barTooltip.start}}
                      y={{PLOT_TOP}}
                      width={{this.bandSize}}
                      height={{sub PLOT_BOTTOM PLOT_TOP}}
                      fill="#ccc"
                    />
                  {{/if}}

                  {{#each this.bars as |bar|}}
                    <path d={{bar.path}} fill={{BAR_COLOR}} />
                  {{/each}}

                  <g stroke={{AXIS_COLOR}} fill="none">
                    <line
                      x1={{PLOT_LEFT}}
                      x2={{PLOT_LEFT}}
                      y1={{PLOT_TOP}}
                      y2={{PLOT_BOTTOM}}
                    />
                    <line
                      x1={{PLOT_LEFT}}
                      x2={{this.plotRight}}
                      y1={{PLOT_BOTTOM}}
                      y2={{PLOT_BOTTOM}}
                    />
                    {{#each this.yTicks as |tick|}}
                      <line
                        x1={{sub PLOT_LEFT 6}}
                        x2={{PLOT_LEFT}}
                        y1={{tick.y}}
                        y2={{tick.y}}
                      />
                    {{/each}}
                    {{#each this.bars as |bar|}}
                      <line
                        x1={{bar.center}}
                        x2={{bar.center}}
                        y1={{PLOT_BOTTOM}}
                        y2={{add PLOT_BOTTOM 6}}
                      />
                    {{/each}}
                  </g>

                  <g fill={{AXIS_COLOR}} font-size="12" text-anchor="end">
                    {{#each this.yTicks as |tick|}}
                      <text
                        x={{sub PLOT_LEFT 8}}
                        y={{tick.y}}
                        dy="0.355em"
                      >{{tick.value}}</text>
                    {{/each}}
                    {{#each this.bars as |bar|}}
                      <text
                        x={{bar.center}}
                        y={{bar.labelY}}
                        dy="0.71em"
                        transform={{bar.labelTransform}}
                      >{{bar.category}}</text>
                    {{/each}}
                  </g>
                </svg>

                <div
                  class="absolute bottom-[5px] left-0 w-full text-center text-[12px]"
                >
                  <span class="inline-flex items-center gap-1">
                    <svg
                      width="14"
                      height="14"
                      viewBox="0 0 32 32"
                      aria-hidden="true"
                    >
                      <path d="M0,4h32v24h-32z" fill={{BAR_COLOR}} />
                    </svg>
                    <span style={{htmlSafe "color: #3b82f6"}}>{{t
                        "item-analytics.categories.rentals-series"
                      }}</span>
                  </span>
                </div>

                {{#if this.barTooltip}}
                  <div
                    class="pointer-events-none absolute z-10 whitespace-nowrap rounded-[6px] border bg-card p-[10px]"
                    style={{this.barTooltip.style}}
                  >
                    <p class="m-0">{{this.barTooltip.category}}</p>
                    <ul class="m-0 p-0">
                      <li
                        class="block py-1"
                        style={{htmlSafe "color: #3b82f6"}}
                      >
                        {{t "item-analytics.categories.rentals-series"}}
                        :
                        {{this.barTooltip.rentals}}
                      </li>
                    </ul>
                  </div>
                {{/if}}
              {{/if}}
            </div>
          {{else}}
            <p class="text-sm text-muted-foreground text-center py-8">
              {{t "item-analytics.no-data"}}
            </p>
          {{/if}}
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle @class="flex items-center gap-2">
            <PieChartIcon class="h-5 w-5" />
            <span>{{t "item-analytics.categories.distribution-title"}}</span>
          </CardTitle>
          <CardDescription>
            {{t "item-analytics.categories.distribution-description"}}
          </CardDescription>
        </CardHeader>
        <CardContent>
          {{#if this.pieData.length}}
            <div
              class="relative h-[300px] w-full"
              {{measureWidth this.setPieWidth}}
            >
              {{#if this.pieWidth}}
                <svg
                  width={{this.pieWidth}}
                  height={{HEIGHT}}
                  viewBox="0 0 {{this.pieWidth}} {{HEIGHT}}"
                  role="img"
                  aria-label={{t
                    "item-analytics.categories.distribution-title"
                  }}
                  {{on "pointerleave" this.handlePiePointerLeave}}
                >
                  {{#each this.slices as |slice index|}}
                    <path
                      d={{slice.path}}
                      fill={{slice.color}}
                      stroke="#fff"
                      {{on "pointermove" (this.pieMove index)}}
                    />
                  {{/each}}
                  {{#each this.slices as |slice|}}
                    <text
                      x={{slice.labelX}}
                      y={{slice.labelY}}
                      fill={{slice.color}}
                      text-anchor={{slice.labelAnchor}}
                      alignment-baseline="middle"
                    >{{slice.label}}</text>
                  {{/each}}
                </svg>

                {{#if this.pieTooltip}}
                  <div
                    class="pointer-events-none absolute z-10 whitespace-nowrap rounded-[6px] border bg-card p-[10px]"
                    style={{this.pieTooltip.style}}
                  >
                    <ul class="m-0 p-0">
                      <li
                        class="block py-1"
                        style={{this.pieTooltip.textStyle}}
                      >
                        {{this.pieTooltip.name}}
                        :
                        {{this.pieTooltip.value}}
                      </li>
                    </ul>
                  </div>
                {{/if}}
              {{/if}}
            </div>
          {{else}}
            <p class="text-sm text-muted-foreground text-center py-8">
              {{t "item-analytics.no-data"}}
            </p>
          {{/if}}
        </CardContent>
      </Card>
    </div>
  </template>
}
