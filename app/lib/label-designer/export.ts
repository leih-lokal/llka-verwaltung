/**
 * Image and PDF export of rendered labels. The React app uses html-to-image
 * and jsPDF; this app has neither, so a label is drawn through an SVG
 * foreignObject onto a canvas, and PDF pages embed that canvas as JPEG.
 */

// SVG images cannot load external fonts, so the label faces are inlined
const FONT_FACES = [
  { file: 'UniversLTStd.woff2', weight: 400 },
  { file: 'UniversLTStd-Bold.woff2', weight: 700 },
  { file: 'UniversLTStd-Black.woff2', weight: 900 },
];

let fontCss: Promise<string> | null = null;

const toDataUrl = (blob: Blob) =>
  new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result as string);
    reader.onerror = () => reject(reader.error ?? new Error('read failed'));
    reader.readAsDataURL(blob);
  });

function loadFontCss(): Promise<string> {
  fontCss ??= Promise.all(
    FONT_FACES.map(async ({ file, weight }) => {
      const res = await fetch(`/type/${file}`);
      if (!res.ok) throw new Error(`font ${file}: ${res.status}`);
      const url = await toDataUrl(await res.blob());
      return `@font-face{font-family:"Univers LT Std";src:url(${url}) format("woff2");font-weight:${weight};font-style:normal;}`;
    }),
  )
    .then((faces) => faces.join(''))
    .catch((err: unknown) => {
      fontCss = null;
      throw err;
    });
  return fontCss;
}

// the app stylesheet (box-sizing, preflight) does not reach the SVG image
function inlineComputedStyles(source: Element, target: Element) {
  const computed = getComputedStyle(source);
  (target as HTMLElement).style.cssText = Array.from(
    computed,
    (prop) => `${prop}:${computed.getPropertyValue(prop)}`,
  ).join(';');
  Array.from(source.children).forEach((child, i) =>
    inlineComputedStyles(child, target.children[i]),
  );
}

/** Draws one `.label-print-area` element on a white canvas. */
export async function labelToCanvas(
  element: HTMLElement,
  pixelRatio = 3,
): Promise<HTMLCanvasElement> {
  const css = await loadFontCss();
  const { width, height } = element.getBoundingClientRect();
  const clone = element.cloneNode(true) as HTMLElement;
  inlineComputedStyles(element, clone);
  const markup = new XMLSerializer().serializeToString(clone);
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}"><foreignObject x="0" y="0" width="100%" height="100%"><div xmlns="http://www.w3.org/1999/xhtml"><style>${css}</style>${markup}</div></foreignObject></svg>`;

  const image = new Image();
  image.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`;
  await image.decode();

  const canvas = document.createElement('canvas');
  canvas.width = Math.round(width * pixelRatio);
  canvas.height = Math.round(height * pixelRatio);
  const ctx = canvas.getContext('2d')!;
  ctx.fillStyle = '#ffffff';
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.scale(pixelRatio, pixelRatio);
  ctx.drawImage(image, 0, 0, width, height);
  return canvas;
}

export function downloadUrl(url: string, filename: string) {
  const link = document.createElement('a');
  link.href = url;
  link.download = filename;
  link.click();
}

const MM_TO_PT = 72 / 25.4;

/** A PDF with one page per canvas, each page `widthMm` x `heightMm`, the canvas filling it. */
export function canvasesToPdf(
  canvases: HTMLCanvasElement[],
  widthMm: number,
  heightMm: number,
): Blob {
  const w = (widthMm * MM_TO_PT).toFixed(2);
  const h = (heightMm * MM_TO_PT).toFixed(2);
  const encoder = new TextEncoder();
  const chunks: Uint8Array[] = [];
  const offsets: number[] = [];
  let length = 0;
  const push = (part: string | Uint8Array) => {
    const bytes = typeof part === 'string' ? encoder.encode(part) : part;
    chunks.push(bytes);
    length += bytes.length;
  };
  const object = (id: number, body: string, stream?: Uint8Array) => {
    offsets[id] = length;
    push(`${id} 0 obj\n${body}\n`);
    if (stream) {
      push('stream\n');
      push(stream);
      push('\nendstream\n');
    }
    push('endobj\n');
  };

  // objects: 1 catalog, 2 page tree, then per page: page, content, image
  const pageIds = canvases.map((_, i) => 3 + i * 3);
  push('%PDF-1.4\n');
  object(1, '<< /Type /Catalog /Pages 2 0 R >>');
  object(
    2,
    `<< /Type /Pages /Kids [${pageIds.map((id) => `${id} 0 R`).join(' ')}] /Count ${canvases.length} >>`,
  );
  canvases.forEach((canvas, i) => {
    const pageId = pageIds[i];
    const jpeg = Uint8Array.from(
      atob(canvas.toDataURL('image/jpeg', 0.95).split(',')[1]),
      (c) => c.charCodeAt(0),
    );
    const content = encoder.encode(`q ${w} 0 0 ${h} 0 0 cm /Im0 Do Q`);
    object(
      pageId,
      `<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${w} ${h}] /Resources << /XObject << /Im0 ${pageId + 2} 0 R >> >> /Contents ${pageId + 1} 0 R >>`,
    );
    object(pageId + 1, `<< /Length ${content.length} >>`, content);
    object(
      pageId + 2,
      `<< /Type /XObject /Subtype /Image /Width ${canvas.width} /Height ${canvas.height} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${jpeg.length} >>`,
      jpeg,
    );
  });

  const xref = length;
  const count = 3 + canvases.length * 3;
  push(`xref\n0 ${count}\n0000000000 65535 f \n`);
  for (let id = 1; id < count; id++)
    push(`${String(offsets[id]).padStart(10, '0')} 00000 n \n`);
  push(
    `trailer\n<< /Size ${count} /Root 1 0 R >>\nstartxref\n${xref}\n%%EOF\n`,
  );
  return new Blob(chunks as BlobPart[], { type: 'application/pdf' });
}
