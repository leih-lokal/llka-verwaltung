/**
 * Markdown to HTML for dashboard notes, in place of react-markdown +
 * remark-gfm. Covers headings, lists, task lists, blockquotes, rules, code,
 * bold, italic, strikethrough and links. Tables and nested lists are not
 * covered. Input is escaped first, so raw HTML in a note renders as text.
 */
import { escapeHtml } from '@/lib/utils/html-escape';

function inline(text: string): string {
  const code: string[] = [];
  return (
    escapeHtml(text)
      .replace(/`([^`]+)`/g, (_match, body: string) => {
        code.push(`<code>${body}</code>`);
        return `\u0000${code.length - 1}\u0000`;
      })
      .replace(
        /\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g,
        '<a href="$2" target="_blank" rel="noopener noreferrer">$1</a>',
      )
      .replace(/\*\*([^*]+)\*\*|__([^_]+)__/g, '<strong>$1$2</strong>')
      .replace(/\*([^*]+)\*|\b_([^_]+)_\b/g, '<em>$1$2</em>')
      .replace(/~~([^~]+)~~/g, '<del>$1</del>')
      // eslint-disable-next-line no-control-regex
      .replace(/\u0000(\d+)\u0000/g, (_match, index: string) => {
        return code[Number(index)] ?? '';
      })
  );
}

function listItem(text: string): string {
  const task = /^\[([ xX])\]\s+(.*)$/.exec(text);
  if (!task) return `<li>${inline(text)}</li>`;
  const checked = task[1] === ' ' ? '' : ' checked';
  return `<li><input type="checkbox" disabled${checked}> ${inline(task[2] ?? '')}</li>`;
}

const UL = /^\s*[-*+]\s+(.*)$/;
const OL = /^\s*\d+[.)]\s+(.*)$/;
const QUOTE = /^\s*>\s?(.*)$/;
const HEADING = /^(#{1,6})\s+(.*)$/;
const RULE = /^\s*([-*_])(\s*\1){2,}\s*$/;
const FENCE = /^\s*```/;

export function renderMarkdown(source: string): string {
  const lines = source.replace(/\r\n?/g, '\n').split('\n');
  const html: string[] = [];
  let i = 0;

  const take = (pattern: RegExp): string[] => {
    const taken: string[] = [];
    for (let m; i < lines.length && (m = pattern.exec(lines[i])); i++) {
      taken.push(m[1] ?? '');
    }
    return taken;
  };

  while (i < lines.length) {
    const line = lines[i];
    const heading = HEADING.exec(line);

    if (!line.trim()) {
      i++;
    } else if (FENCE.test(line)) {
      const body: string[] = [];
      for (i++; i < lines.length && !FENCE.test(lines[i]); i++) {
        body.push(lines[i]);
      }
      i++;
      html.push(`<pre><code>${escapeHtml(body.join('\n'))}</code></pre>`);
    } else if (heading) {
      const level = heading[1].length;
      html.push(`<h${level}>${inline(heading[2] ?? '')}</h${level}>`);
      i++;
    } else if (RULE.test(line)) {
      html.push('<hr>');
      i++;
    } else if (UL.test(line)) {
      html.push(`<ul>${take(UL).map(listItem).join('')}</ul>`);
    } else if (OL.test(line)) {
      html.push(`<ol>${take(OL).map(listItem).join('')}</ol>`);
    } else if (QUOTE.test(line)) {
      html.push(
        `<blockquote><p>${take(QUOTE).map(inline).join('\n')}</p></blockquote>`,
      );
    } else {
      const paragraph: string[] = [];
      for (
        ;
        i < lines.length &&
        lines[i].trim() &&
        ![HEADING, RULE, UL, OL, QUOTE, FENCE].some((p) => p.test(lines[i]));
        i++
      ) {
        paragraph.push(lines[i]);
      }
      html.push(`<p>${paragraph.map(inline).join('\n')}</p>`);
    }
  }

  return html.join('\n');
}
