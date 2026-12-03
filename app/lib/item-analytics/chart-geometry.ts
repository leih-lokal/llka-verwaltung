/**
 * Geometry for the inline SVG charts of the item analytics page, following
 * the recharts defaults the React page used (recharts 2, recharts-scale).
 */

const round = (value: number) => Number(value.toFixed(10));

function digitCount(value: number) {
  return value === 0 ? 1 : Math.floor(Math.log10(Math.abs(value))) + 1;
}

function formatStep(roughStep: number, correction: number) {
  if (roughStep <= 0) return 0;
  const digits = digitCount(roughStep);
  const scale = 10 ** digits;
  const ratioScale = digits !== 1 ? 0.05 : 0.1;
  const ratio = Math.ceil(round(roughStep / scale / ratioScale)) + correction;
  return round(ratio * ratioScale * scale);
}

/**
 * Y axis ticks for the domain [0, max]: recharts-scale getNiceTickValues
 * with tickCount 5 and decimals allowed
 */
export function niceTicks(max: number, tickCount = 5): number[] {
  if (max <= 0) {
    // getTickOfSingleValue(0): the ticks start at 0, step 1
    return Array.from({ length: tickCount }, (_v, i) => i);
  }
  for (let correction = 0; ; correction++) {
    const step = formatStep(max / (tickCount - 1), correction);
    const up = Math.ceil(round(max / step));
    if (up + 1 > tickCount) continue;
    return Array.from({ length: tickCount }, (_v, i) => round(i * step));
  }
}

export interface Point {
  x: number;
  y: number;
}

/** recharts polarToCartesian: angles in degrees, counter-clockwise from 3 o'clock */
export function polarToCartesian(
  cx: number,
  cy: number,
  radius: number,
  angle: number,
): Point {
  const radians = (-angle * Math.PI) / 180;
  return {
    x: cx + Math.cos(radians) * radius,
    y: cy + Math.sin(radians) * radius,
  };
}

export interface PieSlice {
  startAngle: number;
  endAngle: number;
  midAngle: number;
  percent: number;
  path: string;
}

/** Sectors of a full pie (startAngle 0, endAngle 360, no padding) */
export function pieSlices(
  values: number[],
  cx: number,
  cy: number,
  radius: number,
): PieSlice[] {
  const sum = values.reduce((total, value) => total + value, 0);
  let angle = 0;
  return values.map((value) => {
    const percent = sum > 0 ? value / sum : 0;
    const startAngle = angle;
    const endAngle = angle + percent * 360;
    angle = endAngle;
    const start = polarToCartesian(cx, cy, radius, startAngle);
    const end = polarToCartesian(cx, cy, radius, endAngle);
    const largeArc = endAngle - startAngle > 180 ? 1 : 0;
    // an arc whose ends meet draws nothing; a lone slice is a full circle
    const path =
      percent >= 1
        ? `M${cx - radius},${cy}A${radius},${radius},0,1,0,${cx + radius},${cy}A${radius},${radius},0,1,0,${cx - radius},${cy}Z`
        : `M${cx},${cy}L${start.x},${start.y}A${radius},${radius},0,${largeArc},0,${end.x},${end.y}Z`;
    return {
      startAngle,
      endAngle,
      midAngle: (startAngle + endAngle) / 2,
      percent,
      path,
    };
  });
}

/** Bar with rounded top corners (recharts radius [r, r, 0, 0]) */
export function topRoundedBar(
  x: number,
  y: number,
  width: number,
  height: number,
  radius: number,
): string {
  const r = Math.min(radius, width / 2, height);
  if (height <= 0) return '';
  return (
    `M${x},${y + height}L${x},${y + r}` +
    `A${r},${r},0,0,1,${x + r},${y}L${x + width - r},${y}` +
    `A${r},${r},0,0,1,${x + width},${y + r}L${x + width},${y + height}Z`
  );
}
