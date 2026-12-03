/**
 * QR code modules for a numeric label value, as qrcode.react 4.2.0 draws them
 * with `level="M"`: its bundled qrcodegen raises the error correction to the
 * highest level that fits the smallest version.
 */

// ponytail: version 1 and numeric mode only (up to 17 digits), enough for item iids
const SIZE = 21;
const RAW_CODEWORDS = 26;
// medium, quartile, high: the levels qrcodegen tries in this order
const LEVELS = [
  { eccCodewords: 10, formatBits: 0 },
  { eccCodewords: 13, formatBits: 3 },
  { eccCodewords: 17, formatBits: 2 },
];
const PENALTY_N1 = 3;
const PENALTY_N2 = 3;
const PENALTY_N3 = 40;
const PENALTY_N4 = 10;

type Grid = boolean[][];

const getBit = (x: number, i: number) => ((x >>> i) & 1) !== 0;

const appendBits = (value: number, length: number, bits: number[]) => {
  for (let i = length - 1; i >= 0; i--) bits.push((value >>> i) & 1);
};

const rsMultiply = (x: number, y: number) => {
  let z = 0;
  for (let i = 7; i >= 0; i--) {
    z = (z << 1) ^ ((z >>> 7) * 0x11d);
    z ^= ((y >>> i) & 1) * x;
  }
  return z;
};

const rsDivisor = (degree: number) => {
  const result: number[] = Array(degree - 1).fill(0) as number[];
  result.push(1);
  let root = 1;
  for (let i = 0; i < degree; i++) {
    for (let j = 0; j < result.length; j++) {
      result[j] = rsMultiply(result[j], root);
      if (j + 1 < result.length) result[j] ^= result[j + 1];
    }
    root = rsMultiply(root, 2);
  }
  return result;
};

const rsRemainder = (data: number[], divisor: number[]) => {
  const result = divisor.map(() => 0);
  for (const b of data) {
    const factor = b ^ result.shift()!;
    result.push(0);
    divisor.forEach((coef, i) => (result[i] ^= rsMultiply(coef, factor)));
  }
  return result;
};

const maskInverts = (mask: number, x: number, y: number) =>
  [
    (x + y) % 2 === 0,
    y % 2 === 0,
    x % 3 === 0,
    (x + y) % 3 === 0,
    (Math.floor(x / 3) + Math.floor(y / 2)) % 2 === 0,
    ((x * y) % 2) + ((x * y) % 3) === 0,
    (((x * y) % 2) + ((x * y) % 3)) % 2 === 0,
    (((x + y) % 2) + ((x * y) % 3)) % 2 === 0,
  ][mask];

const addHistory = (run: number, history: number[]) => {
  if (history[0] === 0) run += SIZE;
  history.pop();
  history.unshift(run);
};

const countFinderPatterns = (h: number[]) => {
  const n = h[1];
  const core =
    n > 0 && h[2] === n && h[3] === n * 3 && h[4] === n && h[5] === n;
  return (
    (core && h[0] >= n * 4 && h[6] >= n ? 1 : 0) +
    (core && h[6] >= n * 4 && h[0] >= n ? 1 : 0)
  );
};

const terminateAndCount = (color: boolean, run: number, history: number[]) => {
  if (color) {
    addHistory(run, history);
    run = 0;
  }
  addHistory(run + SIZE, history);
  return countFinderPatterns(history);
};

const penaltyScore = (modules: Grid) => {
  let result = 0;
  for (const vertical of [false, true]) {
    for (let a = 0; a < SIZE; a++) {
      let color = false;
      let run = 0;
      const history = [0, 0, 0, 0, 0, 0, 0];
      for (let b = 0; b < SIZE; b++) {
        const cell = vertical ? modules[b][a] : modules[a][b];
        if (cell === color) {
          run++;
          if (run === 5) result += PENALTY_N1;
          else if (run > 5) result++;
        } else {
          addHistory(run, history);
          if (!color) result += countFinderPatterns(history) * PENALTY_N3;
          color = cell;
          run = 1;
        }
      }
      result += terminateAndCount(color, run, history) * PENALTY_N3;
    }
  }
  for (let y = 0; y < SIZE - 1; y++) {
    for (let x = 0; x < SIZE - 1; x++) {
      const c = modules[y][x];
      if (
        c === modules[y][x + 1] &&
        c === modules[y + 1][x] &&
        c === modules[y + 1][x + 1]
      )
        result += PENALTY_N2;
    }
  }
  const dark = modules.flat().filter(Boolean).length;
  const total = SIZE * SIZE;
  result +=
    (Math.ceil(Math.abs(dark * 20 - total * 10) / total) - 1) * PENALTY_N4;
  return result;
};

/** Dark (true) and light modules of the QR code, rows top to bottom. */
export function qrModules(value: string): Grid {
  if (!/^\d{1,17}$/.test(value)) throw new RangeError('Unsupported QR value');

  const data: number[] = [];
  for (let i = 0; i < value.length; i += 3) {
    const digits = value.slice(i, i + 3);
    appendBits(Number(digits), digits.length * 3 + 1, data);
  }
  const usedBits = 4 + 10 + data.length;
  const level = LEVELS.filter(
    (l) => usedBits <= (RAW_CODEWORDS - l.eccCodewords) * 8,
  ).pop()!;
  const capacityBits = (RAW_CODEWORDS - level.eccCodewords) * 8;

  const bits: number[] = [];
  appendBits(1, 4, bits);
  appendBits(value.length, 10, bits);
  bits.push(...data);
  appendBits(0, Math.min(4, capacityBits - bits.length), bits);
  appendBits(0, (8 - (bits.length % 8)) % 8, bits);
  for (let pad = 0xec; bits.length < capacityBits; pad ^= 0xec ^ 0x11)
    appendBits(pad, 8, bits);
  const codewords: number[] = [];
  for (let i = 0; i < bits.length; i += 8)
    codewords.push(bits.slice(i, i + 8).reduce((acc, b) => (acc << 1) | b, 0));
  codewords.push(...rsRemainder(codewords, rsDivisor(level.eccCodewords)));

  const modules: Grid = Array.from({ length: SIZE }, () =>
    Array<boolean>(SIZE).fill(false),
  );
  const isFunction: Grid = modules.map((row) => row.slice());
  const setFunction = (x: number, y: number, dark: boolean) => {
    modules[y][x] = dark;
    isFunction[y][x] = true;
  };

  for (let i = 0; i < SIZE; i++) {
    setFunction(6, i, i % 2 === 0);
    setFunction(i, 6, i % 2 === 0);
  }
  for (const [cx, cy] of [
    [3, 3],
    [SIZE - 4, 3],
    [3, SIZE - 4],
  ] as const) {
    for (let dy = -4; dy <= 4; dy++) {
      for (let dx = -4; dx <= 4; dx++) {
        const dist = Math.max(Math.abs(dx), Math.abs(dy));
        const x = cx + dx;
        const y = cy + dy;
        if (x >= 0 && x < SIZE && y >= 0 && y < SIZE)
          setFunction(x, y, dist !== 2 && dist !== 4);
      }
    }
  }
  const drawFormatBits = (mask: number) => {
    const formatData = (level.formatBits << 3) | mask;
    let rem = formatData;
    for (let i = 0; i < 10; i++) rem = (rem << 1) ^ ((rem >>> 9) * 0x537);
    const f = ((formatData << 10) | rem) ^ 0x5412;
    for (let i = 0; i <= 5; i++) setFunction(8, i, getBit(f, i));
    setFunction(8, 7, getBit(f, 6));
    setFunction(8, 8, getBit(f, 7));
    setFunction(7, 8, getBit(f, 8));
    for (let i = 9; i < 15; i++) setFunction(14 - i, 8, getBit(f, i));
    for (let i = 0; i < 8; i++) setFunction(SIZE - 1 - i, 8, getBit(f, i));
    for (let i = 8; i < 15; i++) setFunction(8, SIZE - 15 + i, getBit(f, i));
    setFunction(8, SIZE - 8, true);
  };
  drawFormatBits(0);

  let i = 0;
  for (let right = SIZE - 1; right >= 1; right -= 2) {
    if (right === 6) right = 5;
    for (let vert = 0; vert < SIZE; vert++) {
      for (let j = 0; j < 2; j++) {
        const x = right - j;
        const y = ((right + 1) & 2) === 0 ? SIZE - 1 - vert : vert;
        if (!isFunction[y][x] && i < codewords.length * 8) {
          modules[y][x] = getBit(codewords[i >>> 3], 7 - (i & 7));
          i++;
        }
      }
    }
  }

  const applyMask = (mask: number) => {
    for (let y = 0; y < SIZE; y++)
      for (let x = 0; x < SIZE; x++)
        if (!isFunction[y][x] && maskInverts(mask, x, y))
          modules[y][x] = !modules[y][x];
  };
  let best = 0;
  let minPenalty = Infinity;
  for (let mask = 0; mask < 8; mask++) {
    applyMask(mask);
    drawFormatBits(mask);
    const penalty = penaltyScore(modules);
    if (penalty < minPenalty) {
      best = mask;
      minPenalty = penalty;
    }
    applyMask(mask);
  }
  applyMask(best);
  drawFormatBits(best);
  return modules;
}

/** SVG path of the dark modules, built as qrcode.react's generatePath builds it. */
export function qrPath(modules: Grid): string {
  const ops: string[] = [];
  modules.forEach((row, y) => {
    let start: number | null = null;
    row.forEach((cell, x) => {
      if (!cell && start !== null) {
        ops.push(`M${start} ${y}h${x - start}v1H${start}z`);
        start = null;
        return;
      }
      if (x === row.length - 1) {
        if (!cell) return;
        ops.push(
          start === null
            ? `M${x},${y} h1v1H${x}z`
            : `M${start},${y} h${x + 1 - start}v1H${start}z`,
        );
        return;
      }
      if (cell && start === null) start = x;
    });
  });
  return ops.join('');
}
