/**
 * Logs page
 */

import Component from '@glimmer/component';
import { tracked } from '@glimmer/tracking';
import { isDestroyed, isDestroying } from '@ember/destroyable';
import { fn } from '@ember/helper';
import { on } from '@ember/modifier';
import type Owner from '@ember/owner';
import { type Registry as Services, service } from '@ember/service';
import { modifier } from 'ember-modifier';
import { t } from 'ember-intl';
import { eq } from 'ember-truth-helpers';
import { LogPrettyView, LogRawView } from '@/components/logs/log-pretty-view';
import { FilterPopover } from '@/components/search/filter-popover';
import { SearchBar } from '@/components/search/search-bar';
import { ColumnSelector } from '@/components/table/column-selector';
import { SortableHeader, ariaSort } from '@/components/table/sortable-header';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { buildListFilter } from '@/lib/customers/list-filter';
import { logsFilterConfig } from '@/lib/filters/filter-configs';
import { ColumnVisibility, ListSort } from '@/lib/list/column-visibility';
import { ListFilters, type ActiveFilter } from '@/lib/list/filters';
import { pb } from '@/lib/pocketbase/client';
import { logsColumnConfig } from '@/lib/tables/column-configs';
import { formatDateTime } from '@/lib/utils/formatting';
import { isRestRequest } from '@/lib/utils/log-parser';
import type { LogEntry, LogEntryRaw, LogLevelString } from '@/types';
import Eye from '~icons/lucide/eye';
import EyeOff from '~icons/lucide/eye-off';

const SEARCH_DEBOUNCE_MS = 500;
const PER_PAGE = 50;
const PRETTY_VIEW_KEY = 'logs_pretty_view';

function normalizeLogLevel(level: number): LogLevelString {
  switch (level) {
    case 4:
      return 'warn';
    case 8:
      return 'error';
    default:
      return 'info';
  }
}

function normalizeLogEntry(raw: LogEntryRaw): LogEntry {
  return { ...raw, level: normalizeLogLevel(raw.level) };
}

function methodBadge(method: string) {
  switch (method) {
    case 'GET':
      return {
        variant: 'outline' as const,
        class: 'bg-blue-500 hover:bg-blue-600 text-white',
      };
    case 'POST':
      return {
        variant: 'outline' as const,
        class: 'bg-green-500 hover:bg-green-600 text-white',
      };
    case 'PATCH':
    case 'PUT':
      return {
        variant: 'outline' as const,
        class: 'bg-yellow-500 hover:bg-yellow-600 text-white',
      };
    case 'DELETE':
      return { variant: 'destructive' as const, class: '' };
    default:
      return { variant: 'outline' as const, class: '' };
  }
}

function readPrettyView() {
  try {
    const stored = localStorage.getItem(PRETTY_VIEW_KEY);
    return stored === null ? true : stored === 'true';
  } catch {
    return true;
  }
}

export class LogsPage extends Component {
  @service declare intl: Services['intl'];

  @tracked logs: LogEntry[] = [];
  @tracked isLoading = true;
  @tracked isLoadingMore = false;
  @tracked error: string | null = null;
  @tracked currentPage = 1;
  @tracked hasMore = true;
  @tracked searchQuery = '';
  @tracked debouncedSearch = '';
  @tracked showPrettyView = readPrettyView();
  @tracked expandedLogs = new Set<string>();

  filters: ListFilters;
  columns = new ColumnVisibility({ entity: 'logs', config: logsColumnConfig });
  sort = new ListSort(logsColumnConfig);

  private searchTimer?: ReturnType<typeof setTimeout>;
  // Bumped by every list request so responses of superseded ones are dropped
  private requestId = 0;

  constructor(owner: Owner, args: object) {
    super(owner, args);
    this.filters = new ListFilters({
      entity: 'logs',
      config: logsFilterConfig,
      defaultFilters: [
        {
          type: 'category',
          field: 'data.method',
          operator: '=',
          value: '__none__',
          label: this.intl.t('logs.default-filter'),
        },
      ],
    });
    this.reloadFirstPage();
  }

  willDestroy() {
    super.willDestroy();
    clearTimeout(this.searchTimer);
  }

  private get isGone() {
    return isDestroying(this) || isDestroyed(this);
  }

  fetchLogs = async (page: number) => {
    const requestId = ++this.requestId;
    const isStale = () => this.isGone || requestId !== this.requestId;

    try {
      const isInitialLoad = page === 1;
      if (isInitialLoad) {
        this.isLoading = true;
      } else {
        this.isLoadingMore = true;
      }

      const filter = buildListFilter(
        this.filters.activeFilters,
        this.debouncedSearch,
        logsFilterConfig,
      );
      const params = new URLSearchParams({
        page: page.toString(),
        perPage: PER_PAGE.toString(),
        sort: this.sort.sortField,
        fields: 'id,created,level,message,data',
      });
      if (filter) params.set('filter', filter);

      const result = await pb.send<{ items: LogEntryRaw[] }>(
        `/api/logs?${params.toString()}`,
        { method: 'GET' },
      );
      if (isStale()) return;

      const normalizedLogs = result.items.map(normalizeLogEntry);
      this.logs = isInitialLoad
        ? normalizedLogs
        : [...this.logs, ...normalizedLogs];
      this.hasMore = result.items.length === PER_PAGE;
      this.currentPage = page + 1;
      this.error = null;
    } catch (err) {
      if (isStale()) return;
      console.error('Error fetching logs:', err);
      this.error =
        err instanceof Error ? err.message : this.intl.t('logs.load-error');
    } finally {
      if (!isStale()) {
        this.isLoading = false;
        this.isLoadingMore = false;
      }
    }
  };

  reloadFirstPage = () => {
    this.logs = [];
    this.currentPage = 1;
    this.hasMore = true;
    void this.fetchLogs(1);
  };

  observeEnd = modifier(
    (
      element: HTMLElement,
      [page, hasMore, isLoadingMore]: [number, boolean, boolean],
    ) => {
      const observer = new IntersectionObserver(
        (entries) => {
          if (
            entries[0]?.isIntersecting &&
            hasMore &&
            !this.isLoading &&
            !isLoadingMore
          ) {
            void this.fetchLogs(page);
          }
        },
        { threshold: 0.1 },
      );
      observer.observe(element);
      return () => observer.disconnect();
    },
  );

  private reloadIfFiltersChanged(change: () => void) {
    const before = this.filters.activeFilters;
    change();
    if (this.filters.activeFilters !== before) this.reloadFirstPage();
  }

  addFilter = (filter: Omit<ActiveFilter, 'id'>) =>
    this.reloadIfFiltersChanged(() => this.filters.addFilter(filter));

  removeFilter = (filterId: string) =>
    this.reloadIfFiltersChanged(() => this.filters.removeFilter(filterId));

  clearAllFilters = () =>
    this.reloadIfFiltersChanged(() => this.filters.clearAllFilters());

  toggleSort = (columnId: string) => {
    const before = this.sort.sortField;
    this.sort.toggle(columnId);
    if (this.sort.sortField !== before) this.reloadFirstPage();
  };

  setSearchQuery = (value: string) => {
    this.searchQuery = value;
    clearTimeout(this.searchTimer);
    this.searchTimer = setTimeout(() => {
      if (this.debouncedSearch === value) return;
      this.debouncedSearch = value;
      this.reloadFirstPage();
    }, SEARCH_DEBOUNCE_MS);
  };

  toggleGlobalView = () => {
    this.showPrettyView = !this.showPrettyView;
    // per-row overrides are relative to the global view
    this.expandedLogs = new Set();
    try {
      localStorage.setItem(PRETTY_VIEW_KEY, String(this.showPrettyView));
    } catch {
      // storage unavailable: the choice lasts for this visit
    }
  };

  toggleLogView = (logId: string) => {
    const next = new Set(this.expandedLogs);
    if (next.has(logId)) {
      next.delete(logId);
    } else {
      next.add(logId);
    }
    this.expandedLogs = next;
  };

  shouldShowPretty = (logId: string) =>
    this.showPrettyView !== this.expandedLogs.has(logId);

  get headerCells() {
    return this.columns.orderedVisibleColumns.map((id) => {
      const column = logsColumnConfig.columns.find((c) => c.id === id);
      const direction = this.sort.direction(id);
      return {
        id,
        label: column?.label ?? '',
        sortable: column?.sortable ?? false,
        direction,
        ariaSort: ariaSort(direction),
      };
    });
  }

  <template>
    <div class="h-full flex flex-col">
      <div class="border-b-2 border-primary bg-background p-4">
        <div class="flex gap-2">
          <FilterPopover
            @open={{this.filters.isFilterPopoverOpen}}
            @onOpenChange={{this.filters.setIsFilterPopoverOpen}}
            @statusFilters={{logsFilterConfig.statusFilters}}
            @dateFilters={{logsFilterConfig.dateFilters}}
            @categoryFilters={{logsFilterConfig.categoryFilters}}
            @activeFilters={{this.filters.activeFilters}}
            @onAddFilter={{this.addFilter}}
            @onRemoveFilter={{this.removeFilter}}
            @onClearAll={{this.clearAllFilters}}
          >
            <div class="flex-1">
              <SearchBar
                @value={{this.searchQuery}}
                @onChange={{this.setSearchQuery}}
                @placeholder={{t "logs.search"}}
                @disabled={{this.isLoading}}
                @filters={{this.filters.activeFilters}}
                @onRemoveFilter={{this.removeFilter}}
                @onFilterClick={{this.filters.toggleFilterPopover}}
                @filterCount={{this.filters.filterCount}}
              />
            </div>
          </FilterPopover>
          <ColumnSelector
            @columns={{logsColumnConfig.columns}}
            @visibleColumns={{this.columns.visibleColumns}}
            @columnOrder={{this.columns.columnOrder}}
            @onToggle={{this.columns.toggleColumn}}
            @onReset={{this.columns.resetColumns}}
            @onResetOrder={{this.columns.resetOrder}}
            @onReorderColumns={{this.columns.reorderColumns}}
            @hiddenCount={{this.columns.hiddenCount}}
          />
          <Button
            @size="sm"
            @variant={{if this.showPrettyView "default" "outline"}}
            @class="h-10"
            {{on "click" this.toggleGlobalView}}
          >
            {{#if this.showPrettyView}}
              <Eye class="h-4 w-4 mr-2" />
              {{t "logs.pretty"}}
            {{else}}
              <EyeOff class="h-4 w-4 mr-2" />
              {{t "logs.raw"}}
            {{/if}}
          </Button>
        </div>
      </div>

      <div class="flex-1 overflow-auto p-4">
        {{#if this.isLoading}}
          <div role="status" class="flex items-center justify-center py-8">
            <div
              aria-hidden="true"
              class="h-8 w-8 animate-spin border-4 border-primary border-t-transparent"
            ></div>
            <span class="sr-only">{{t "logs.loading"}}</span>
          </div>
        {{else if this.error}}
          <div class="text-center py-8">
            <p class="text-destructive font-medium">
              {{t "logs.error" error=this.error}}
            </p>
            <p class="text-sm text-muted-foreground mt-2">
              {{t "logs.connection-hint"}}
            </p>
          </div>
        {{else if this.logs.length}}
          <table class="w-full">
            <thead>
              <tr class="border-b-2 border-primary">
                {{#each this.headerCells key="id" as |cell|}}
                  <th class="px-4 py-3 text-left" aria-sort={{cell.ariaSort}}>
                    {{#if cell.sortable}}
                      <SortableHeader
                        @label={{cell.label}}
                        @sortDirection={{cell.direction}}
                        @onSort={{fn this.toggleSort cell.id}}
                      />
                    {{else}}
                      <span class="text-sm font-medium">{{cell.label}}</span>
                    {{/if}}
                  </th>
                {{/each}}
              </tr>
            </thead>
            <tbody>
              {{#each this.logs key="id" as |entry|}}
                <tr class="border-b transition-colors hover:bg-muted/50">
                  {{#each this.columns.orderedVisibleColumns as |columnId|}}
                    <td class="px-4 py-3">
                      {{#if (eq columnId "created")}}
                        <span class="text-sm">{{formatDateTime
                            entry.created
                          }}</span>
                      {{else if (eq columnId "level")}}
                        <div class="flex items-center gap-2">
                          {{#if (eq entry.level "info")}}
                            <Badge @class="bg-green-500 hover:bg-green-600">
                              {{t "logs.level.info"}}
                            </Badge>
                          {{else if (eq entry.level "warn")}}
                            <Badge @class="bg-yellow-500 hover:bg-yellow-600">
                              {{t "logs.level.warn"}}
                            </Badge>
                          {{else if (eq entry.level "error")}}
                            <Badge @variant="destructive">
                              {{t "logs.level.error"}}
                            </Badge>
                          {{/if}}
                        </div>
                      {{else if (eq columnId "method")}}
                        {{#if entry.data.method}}
                          {{#let (methodBadge entry.data.method) as |badge|}}
                            <Badge
                              @variant={{badge.variant}}
                              @class={{badge.class}}
                            >
                              {{entry.data.method}}
                            </Badge>
                          {{/let}}
                        {{else}}
                          <span class="text-sm text-muted-foreground">—</span>
                        {{/if}}
                      {{else if (eq columnId "message")}}
                        {{#if (isRestRequest entry)}}
                          {{#if (this.shouldShowPretty entry.id)}}
                            <LogPrettyView
                              @log={{entry}}
                              @onToggle={{fn this.toggleLogView entry.id}}
                            />
                          {{else}}
                            <LogRawView
                              @log={{entry}}
                              @onToggle={{fn this.toggleLogView entry.id}}
                            />
                          {{/if}}
                        {{else}}
                          <span
                            class="text-sm font-mono break-words"
                          >{{entry.message}}</span>
                        {{/if}}
                      {{/if}}
                    </td>
                  {{/each}}
                </tr>
              {{/each}}
            </tbody>
          </table>

          <div role="status">
            {{#if this.isLoadingMore}}
              <div
                class="flex items-center justify-center gap-2 py-4 text-muted-foreground"
              >
                <div
                  aria-hidden="true"
                  class="h-4 w-4 animate-spin rounded-full border-2 border-current border-t-transparent"
                ></div>
                <span>{{t "logs.loading-more"}}</span>
              </div>
            {{/if}}
          </div>

          <div
            class="h-4"
            {{this.observeEnd this.currentPage this.hasMore this.isLoadingMore}}
          ></div>
        {{else}}
          <div class="text-center py-8">
            <p class="text-muted-foreground">
              {{#if this.debouncedSearch}}
                {{t "logs.no-results"}}
              {{else}}
                {{t "logs.empty"}}
              {{/if}}
            </p>
          </div>
        {{/if}}
      </div>
    </div>
  </template>
}
