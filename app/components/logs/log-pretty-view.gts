/**
 * Pretty view component for REST request logs
 */

import type { TOC } from '@ember/component/template-only';
import { on } from '@ember/modifier';
import { t } from 'ember-intl';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import {
  extractStatusCode,
  formatQueryParams,
  generateRequestTitle,
  getStatusCodeColor,
  parseRestRequestMessage,
} from '@/lib/utils/log-parser';
import type { LogEntry } from '@/types';
import Eye from '~icons/lucide/eye';
import EyeOff from '~icons/lucide/eye-off';

interface LogViewSignature {
  Args: {
    log: LogEntry;
    onToggle: () => void;
  };
}

function prettyParts(log: LogEntry) {
  const parsed = parseRestRequestMessage(log.message);
  const { statusCode, statusText } = extractStatusCode(log.data, log.message);
  return {
    parsed,
    statusCode,
    statusText,
    title: generateRequestTitle(
      log.data?.method || '',
      parsed.endpoint,
      statusCode,
    ),
    params: formatQueryParams(parsed.queryParams, 60),
    statusClass: `text-sm font-mono font-medium ${statusCode ? getStatusCodeColor(statusCode) : ''}`,
  };
}

export const LogPrettyView: TOC<LogViewSignature> = <template>
  {{#let (prettyParts @log) as |p|}}
    <div class="space-y-1.5">
      <div class="flex items-center gap-2">
        <Button
          @variant="ghost"
          @size="sm"
          @class="h-6 w-6 p-0"
          title={{t "logs.show-raw"}}
          {{on "click" @onToggle}}
        >
          <Eye class="h-3.5 w-3.5" />
        </Button>

        {{#if @log.data.method}}
          <Badge @variant="outline" @class="font-mono text-xs">
            {{@log.data.method}}
          </Badge>
        {{/if}}

        <span class="text-sm font-semibold text-foreground">
          {{p.title}}
        </span>
      </div>

      <div class="flex items-start gap-2">
        <span class="text-xs text-muted-foreground font-medium min-w-[70px]">
          {{t "logs.endpoint"}}
        </span>
        <span class="text-sm font-mono break-all">
          {{p.parsed.endpoint}}
        </span>
      </div>

      {{#if p.parsed.queryString}}
        <div class="flex items-start gap-2">
          <span class="text-xs text-muted-foreground font-medium min-w-[70px]">
            {{t "logs.params"}}
          </span>
          <span class="text-sm font-mono text-muted-foreground break-all">
            {{p.params}}
          </span>
        </div>
      {{/if}}

      {{#if p.statusCode}}
        <div class="flex items-start gap-2">
          <span class="text-xs text-muted-foreground font-medium min-w-[70px]">
            {{t "logs.status"}}
          </span>
          <span class={{p.statusClass}}>
            {{p.statusCode}}
            {{p.statusText}}
          </span>
        </div>
      {{/if}}
    </div>
  {{/let}}
</template>;

export const LogRawView: TOC<LogViewSignature> = <template>
  <div class="flex items-start gap-2">
    <Button
      @variant="ghost"
      @size="sm"
      @class="h-6 w-6 p-0 flex-shrink-0"
      title={{t "logs.show-pretty"}}
      {{on "click" @onToggle}}
    >
      <EyeOff class="h-3.5 w-3.5" />
    </Button>
    <span class="text-sm font-mono break-words">
      {{@log.message}}
    </span>
  </div>
</template>;
