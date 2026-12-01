/**
 * Dashboard stats chart component
 * Displays historical trends for customers, rentals, and items as an inline
 * SVG line chart laid out like the recharts chart of the React app
 */
import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { on } from '@ember/modifier';
import { htmlSafe } from '@ember/template';
import { modifier } from 'ember-modifier';
import { Skeleton } from '@/components/ui/skeleton';
import type { StatsResponse } from '@/lib/api/stats';
import { transformStatsForChart, type ChartDataPoint } from '@/lib/utils/stats';

type SeriesKey = 'activeCustomers' | 'rentals' | 'newCustomers' | 'totalItems';

const SERIES: { key: SeriesKey; label: string; color: string }[] = [
  { key: 'activeCustomers', label: 'Aktive Nutzer:innen', color: '#f20c0d' },
  { key: 'rentals', label: 'Anzahl Ausleihen', color: '#3b0617' },
  { key: 'newCustomers', label: 'Neue Nutzer:innen', color: '#f9b4be' },
  { key: 'totalItems', label: 'Anzahl Gegenstände', color: '#620c24' },
];

// recharts layout: margin 5/10/5/10, y axis 60 wide, x axis 80 high
const SVG_HEIGHT = 372;
const PLOT = { left: 70, right: 10, top: 5, bottom: 287 };
const TICK_MARGIN = 8;
// px between two labels rotated by 45 degrees
const MIN_LABEL_GAP = 24;

interface Point {
  x: number;
  y: number;
}

function niceStep(max: number): number {
  const raw = Math.max(max, 1) / 4;
  const magnitude = 10 ** Math.floor(Math.log10(raw));
  const factor = [1, 2, 2.5, 5, 10].find((f) => f * magnitude >= raw) ?? 10;
  return Math.max(1, Math.ceil(factor * magnitude));
}

/** Monotone cubic path through the points (recharts type="monotone") */
function monotonePath(points: Point[]): string {
  const first = points[0];
  if (!first) return '';
  const slopes = points.slice(1).map((p, i) => {
    const prev = points[i];
    return (p.y - prev.y) / (p.x - prev.x);
  });
  const tangents = points.map((_p, i) => {
    const before = slopes[i - 1];
    const after = slopes[i];
    if (before === undefined) return after ?? 0;
    if (after === undefined) return before;
    if (before * after <= 0) return 0;
    return (
      Math.sign(before) *
      Math.min(
        Math.abs(before),
        Math.abs(after),
        Math.abs(before + after) / 4,
      ) *
      2
    );
  });

  let d = `M${first.x},${first.y}`;
  for (let i = 1; i < points.length; i++) {
    const a = points[i - 1];
    const b = points[i];
    const third = (b.x - a.x) / 3;
    d += `C${a.x + third},${a.y + tangents[i - 1] * third},${b.x - third},${b.y - tangents[i] * third},${b.x},${b.y}`;
  }
  return d;
}

export interface StatsChartSignature {
  Args: {
    stats: StatsResponse | null;
    loading?: boolean;
  };
}

export class StatsChart extends Component<StatsChartSignature> {
  @tracked width = 0;
  @tracked activeIndex: number | null = null;

  measure = modifier((element: HTMLElement) => {
    const observer = new ResizeObserver(([entry]) => {
      this.width = Math.round(entry?.contentRect.width ?? 0);
    });
    observer.observe(element);
    return () => observer.disconnect();
  });

  get chartData(): ChartDataPoint[] {
    return this.args.stats ? transformStatsForChart(this.args.stats) : [];
  }

  get plotRight() {
    return this.width - PLOT.right;
  }

  xAt = (index: number) => {
    const count = this.chartData.length;
    const span = this.plotRight - PLOT.left;
    return count > 1
      ? PLOT.left + (span * index) / (count - 1)
      : PLOT.left + span / 2;
  };

  get yStep() {
    return niceStep(
      Math.max(
        0,
        ...this.chartData.flatMap((row) => SERIES.map((s) => row[s.key])),
      ),
    );
  }

  get yMax() {
    const max = Math.max(
      0,
      ...this.chartData.flatMap((row) => SERIES.map((s) => row[s.key])),
    );
    return Math.max(this.yStep, Math.ceil(max / this.yStep) * this.yStep);
  }

  yAt = (value: number) =>
    PLOT.bottom - (value / this.yMax) * (PLOT.bottom - PLOT.top);

  get yTicks() {
    const step = this.yStep;
    const ticks = [];
    for (let value = 0; value <= this.yMax; value += step) {
      ticks.push({ value, y: this.yAt(value) });
    }
    return ticks;
  }

  get xTicks() {
    const count = this.chartData.length;
    const gap = count > 1 ? (this.plotRight - PLOT.left) / (count - 1) : 0;
    const every = gap > 0 ? Math.max(1, Math.ceil(MIN_LABEL_GAP / gap)) : 1;
    const labelY = PLOT.bottom + TICK_MARGIN;
    // count back from the last month, so the current month is labelled
    return this.chartData.flatMap((row, index) => {
      if ((count - 1 - index) % every !== 0) return [];
      const x = this.xAt(index);
      return [
        {
          x,
          label: row.month,
          labelY,
          transform: `rotate(-45, ${x}, ${labelY})`,
        },
      ];
    });
  }

  get lines() {
    return SERIES.map((series) => {
      const points = this.chartData.map((row, index) => ({
        x: this.xAt(index),
        y: this.yAt(row[series.key]),
      }));
      return { ...series, points, path: monotonePath(points) };
    });
  }

  get legend() {
    return SERIES.map((series) => ({
      ...series,
      swatch: htmlSafe(`background-color: ${series.color}`),
    }));
  }

  get tooltip() {
    const index = this.activeIndex;
    const row = index === null ? undefined : this.chartData[index];
    if (index === null || !row) return null;
    const x = this.xAt(index);
    const onLeft = x > this.width / 2;
    return {
      x,
      month: row.month,
      rows: SERIES.map((series) => ({
        ...series,
        value: row[series.key].toLocaleString(),
        y: this.yAt(row[series.key]),
        swatch: htmlSafe(`background-color: ${series.color}`),
      })),
      style: htmlSafe(
        onLeft
          ? `right: ${this.width - x + 12}px; top: 40px`
          : `left: ${x + 12}px; top: 40px`,
      ),
    };
  }

  handlePointerMove = (event: PointerEvent) => {
    const count = this.chartData.length;
    const svg = event.currentTarget as SVGSVGElement;
    const x = event.clientX - svg.getBoundingClientRect().left;
    if (count === 0 || x < PLOT.left - 5 || x > this.plotRight + 5) {
      this.activeIndex = null;
      return;
    }
    const gap = count > 1 ? (this.plotRight - PLOT.left) / (count - 1) : 1;
    this.activeIndex = Math.min(
      count - 1,
      Math.max(0, Math.round((x - PLOT.left) / gap)),
    );
  };

  handlePointerLeave = () => {
    this.activeIndex = null;
  };

  <template>
    {{#if @loading}}
      <Skeleton @class="h-[400px] w-full" />
    {{else if this.chartData.length}}
      <div>
        <p class="text-sm text-muted-foreground mb-4">
          Entwicklung über die letzten 2 Jahre
        </p>
        <div
          class="relative flex h-[400px] w-full flex-col justify-center text-xs"
          {{this.measure}}
        >
          {{#if this.width}}
            <svg
              width={{this.width}}
              height={{SVG_HEIGHT}}
              viewBox="0 0 {{this.width}} {{SVG_HEIGHT}}"
              role="img"
              aria-label="Entwicklung über die letzten 2 Jahre"
              class="shrink-0"
              {{on "pointermove" this.handlePointerMove}}
              {{on "pointerleave" this.handlePointerLeave}}
            >
              <g class="stroke-border/50" stroke-dasharray="3 3" fill="none">
                {{#each this.yTicks key="value" as |tick|}}
                  <line
                    x1={{PLOT.left}}
                    x2={{this.plotRight}}
                    y1={{tick.y}}
                    y2={{tick.y}}
                  />
                {{/each}}
                {{#each this.xTicks key="label" as |tick|}}
                  <line
                    x1={{tick.x}}
                    x2={{tick.x}}
                    y1={{PLOT.top}}
                    y2={{PLOT.bottom}}
                  />
                {{/each}}
              </g>

              <g class="fill-muted-foreground" text-anchor="end">
                {{#each this.yTicks key="value" as |tick|}}
                  <text x="62" y={{tick.y}} dy="0.355em">{{tick.value}}</text>
                {{/each}}
                {{#each this.xTicks key="label" as |tick|}}
                  <text
                    x={{tick.x}}
                    y={{tick.labelY}}
                    dy="0.71em"
                    transform={{tick.transform}}
                  >{{tick.label}}</text>
                {{/each}}
              </g>

              {{#if this.tooltip}}
                <line
                  class="stroke-muted-foreground"
                  stroke-width="1"
                  x1={{this.tooltip.x}}
                  x2={{this.tooltip.x}}
                  y1={{PLOT.top}}
                  y2={{PLOT.bottom}}
                />
              {{/if}}

              {{#each this.lines key="key" as |line|}}
                <path
                  d={{line.path}}
                  fill="none"
                  stroke={{line.color}}
                  stroke-width="2"
                />
                {{#each line.points as |point|}}
                  <circle
                    cx={{point.x}}
                    cy={{point.y}}
                    r="3"
                    fill="#fff"
                    stroke={{line.color}}
                    stroke-width="2"
                  />
                {{/each}}
              {{/each}}

              {{#if this.tooltip}}
                {{#each this.tooltip.rows key="key" as |row|}}
                  <circle
                    cx={{this.tooltip.x}}
                    cy={{row.y}}
                    r="5"
                    fill={{row.color}}
                    stroke="#fff"
                    stroke-width="2"
                  />
                {{/each}}
              {{/if}}
            </svg>

            <div class="flex items-center justify-center gap-4 pt-3">
              {{#each this.legend key="key" as |entry|}}
                <div class="flex items-center gap-1.5">
                  <div
                    class="h-2 w-2 shrink-0 rounded-[2px]"
                    style={{entry.swatch}}
                  ></div>
                  {{entry.label}}
                </div>
              {{/each}}
            </div>

            {{#if this.tooltip}}
              <div
                class="border-border/50 bg-background pointer-events-none absolute z-10 grid min-w-[8rem] items-start gap-1.5 rounded-lg border px-2.5 py-1.5 text-xs shadow-xl"
                style={{this.tooltip.style}}
              >
                <div class="font-medium">{{this.tooltip.month}}</div>
                <div class="grid gap-1.5">
                  {{#each this.tooltip.rows key="key" as |row|}}
                    <div class="flex w-full flex-wrap items-center gap-2">
                      <div
                        class="h-2.5 w-2.5 shrink-0 rounded-[2px]"
                        style={{row.swatch}}
                      ></div>
                      <div
                        class="flex flex-1 items-center justify-between gap-4 leading-none"
                      >
                        <span class="text-muted-foreground">{{row.label}}</span>
                        <span
                          class="text-foreground font-mono font-medium tabular-nums"
                        >{{row.value}}</span>
                      </div>
                    </div>
                  {{/each}}
                </div>
              </div>
            {{/if}}
          {{/if}}
        </div>
      </div>
    {{else}}
      <div class="h-[400px] flex items-center justify-center">
        <p class="text-muted-foreground">Keine Statistikdaten gefunden</p>
      </div>
    {{/if}}
  </template>
}
