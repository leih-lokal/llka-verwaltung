/**
 * Generic help panel for detail sheet forms
 * Displays static help content in the sheet overlay area
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { on } from '@ember/modifier';
import { htmlSafe } from '@ember/template';
import { Button } from '@/components/ui/button';
import { escapeHtml } from '@/lib/utils/html-escape';
import ChevronLeft from '~icons/lucide/chevron-left';
import ChevronRight from '~icons/lucide/chevron-right';
import HelpCircle from '~icons/lucide/circle-question-mark';
import { t } from 'ember-intl';

const STORAGE_KEY = 'help_panel_collapsed';
const TTL_MS = 12 * 60 * 60 * 1000;

/**
 * Collapsed state of the help panel, shared by all sheets and kept in
 * localStorage for 12 hours (port of hooks/use-help-collapsed.ts).
 */
export class HelpCollapsed {
  @tracked isCollapsed = HelpCollapsed.read();

  private static read(): boolean {
    try {
      const stored = localStorage.getItem(STORAGE_KEY);
      if (!stored) return true;
      const parsed = JSON.parse(stored) as {
        isCollapsed: boolean;
        timestamp: number;
      };
      if (Date.now() - parsed.timestamp > TTL_MS) {
        localStorage.removeItem(STORAGE_KEY);
        return true;
      }
      return parsed.isCollapsed;
    } catch {
      return true;
    }
  }

  toggle = () => {
    this.isCollapsed = !this.isCollapsed;
    try {
      localStorage.setItem(
        STORAGE_KEY,
        JSON.stringify({
          isCollapsed: this.isCollapsed,
          timestamp: Date.now(),
        }),
      );
    } catch {
      // The state then lasts until the sheet closes
    }
  };
}

function inline(text: string) {
  return escapeHtml(text)
    .replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>')
    .replace(/\*(.+?)\*/g, '<em>$1</em>')
    .replace(/`(.+?)`/g, '<code>$1</code>');
}

// ponytail: covers what lib/constants/documentation.ts uses (headings,
// paragraphs, lists, bold, italic, code); add a markdown library for more
function renderMarkdown(markdown: string) {
  const html: string[] = [];
  let paragraph: string[] = [];
  let list: { tag: 'ul' | 'ol'; items: string[] } | null = null;

  const flush = () => {
    if (paragraph.length) html.push(`<p>${inline(paragraph.join('\n'))}</p>`);
    if (list) {
      const items = list.items.map((item) => `<li>${inline(item)}</li>`);
      html.push(`<${list.tag}>${items.join('')}</${list.tag}>`);
    }
    paragraph = [];
    list = null;
  };

  for (const line of markdown.split('\n')) {
    const heading = line.match(/^(#{1,6})\s+(.*)$/);
    const bullet = line.match(/^\s*[-*]\s+(.*)$/);
    const numbered = line.match(/^\s*\d+\.\s+(.*)$/);
    const item = bullet ?? numbered;

    if (heading) {
      flush();
      const level = heading[1].length;
      html.push(`<h${level}>${inline(heading[2])}</h${level}>`);
    } else if (item) {
      const tag = bullet ? 'ul' : 'ol';
      if (paragraph.length || (list && list.tag !== tag)) flush();
      list ??= { tag, items: [] };
      list.items.push(item[1]);
    } else if (!line.trim()) {
      flush();
    } else {
      if (list) flush();
      paragraph.push(line.trim());
    }
  }
  flush();

  return htmlSafe(html.join('\n'));
}

export interface FormHelpPanelSignature {
  Args: {
    /** The markdown content to display */
    content: string;
    isCollapsed: boolean;
    onToggle: () => void;
    /** Default "Hilfe zum Bearbeiten" */
    title?: string;
  };
}

/**
 * Help panel component for detail sheet edit mode
 * Renders in the overlay/backdrop area to the left of the sheet
 */
export class FormHelpPanel extends Component<FormHelpPanelSignature> {
  get html() {
    return renderMarkdown(this.args.content);
  }

  <template>
    {{#if @isCollapsed}}
      <div
        class="hidden lg:flex flex-col items-center absolute my-20 left-0 top-0 bottom-0 w-12 bg-background/95 backdrop-blur-sm border-r animate-in slide-in-from-left duration-300"
      >
        <Button
          @variant="ghost"
          @size="icon"
          @class="mt-4"
          aria-label={{t "help-panel.show"}}
          {{on "click" @onToggle}}
        >
          <ChevronRight class="size-5" />
        </Button>
        <div class="flex-1 flex items-center justify-center">
          <span
            class="text-xs text-muted-foreground [writing-mode:vertical-rl] rotate-180"
          >
            {{t "help-panel.label"}}
          </span>
        </div>
      </div>
    {{else}}
      <div
        class="hidden lg:flex flex-col absolute my-20 left-0 top-0 bottom-0 w-[calc(100vw-min(90vw,56rem)-10vw)] bg-background/95 backdrop-blur-sm border-r animate-in slide-in-from-left duration-300"
      >
        <div
          class="border-b px-6 py-4 flex items-center justify-between shrink-0"
        >
          <div class="flex items-center gap-2">
            <HelpCircle class="size-5 text-muted-foreground" />
            <h3 class="font-semibold">{{if
                @title
                @title
                (t "help-panel.title")
              }}</h3>
          </div>
          <Button
            @variant="ghost"
            @size="icon"
            @class="h-8 w-8"
            aria-label={{t "help-panel.hide"}}
            {{on "click" @onToggle}}
          >
            <ChevronLeft class="size-4" />
          </Button>
        </div>

        <div class="flex-1 overflow-y-auto px-6 py-6">
          <div class="markdown-prose prose-sm max-w-none">
            {{this.html}}
          </div>
        </div>
      </div>
    {{/if}}
  </template>
}
