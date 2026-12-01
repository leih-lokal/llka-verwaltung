/**
 * Column visibility, column order and sort state of a list page (port of
 * hooks/use-column-visibility.ts and the sort handling of the list pages).
 */

import { tracked } from '@glimmer/tracking';
import type { EntityColumnConfig } from '@/lib/tables/column-configs';
import type { ListEntity } from '@/lib/list/filters';

export type SortDirection = 'asc' | 'desc' | null;

export interface ColumnVisibilityOptions {
  /** Entity type for the localStorage keys */
  entity: ListEntity;
  config: EntityColumnConfig;
  /** Enable localStorage persistence (default true) */
  persist?: boolean;
}

function read<T>(key: string, persist: boolean): T | null {
  if (!persist) return null;
  try {
    const stored = localStorage.getItem(key);
    return stored === null ? null : (JSON.parse(stored) as T);
  } catch {
    return null;
  }
}

export class ColumnVisibility {
  @tracked visibleColumns: string[];
  @tracked columnOrder: string[];
  @tracked verticalDividers: boolean;

  private readonly config: EntityColumnConfig;
  private readonly persist: boolean;
  private readonly entity: ListEntity;

  constructor({ entity, config, persist = true }: ColumnVisibilityOptions) {
    this.entity = entity;
    this.config = config;
    this.persist = persist;

    this.visibleColumns =
      read<string[]>(`column_visibility_${entity}`, persist) ??
      this.defaultVisibleColumns;

    const savedOrder = read<string[]>(`column_order_${entity}`, persist);
    if (savedOrder) {
      // Drop columns that no longer exist, append columns added since
      const current = this.defaultColumnOrder;
      const valid = savedOrder.filter((id) => current.includes(id));
      this.columnOrder = [
        ...valid,
        ...current.filter((id) => !valid.includes(id)),
      ];
    } else {
      this.columnOrder = this.defaultColumnOrder;
    }

    this.verticalDividers =
      read<boolean>(`vertical_dividers_${entity}`, persist) ?? false;
  }

  private persistValue(key: string, value: unknown) {
    if (!this.persist) return;
    try {
      localStorage.setItem(`${key}_${this.entity}`, JSON.stringify(value));
    } catch (error) {
      console.error(`Failed to save ${key} to localStorage:`, error);
    }
  }

  private setVisible(columns: string[]) {
    this.visibleColumns = columns;
    this.persistValue('column_visibility', columns);
  }

  private setOrder(order: string[]) {
    this.columnOrder = order;
    this.persistValue('column_order', order);
  }

  get defaultVisibleColumns() {
    return this.config.columns
      .filter((col) => col.defaultVisible)
      .map((col) => col.id);
  }

  get defaultColumnOrder() {
    return this.config.columns.map((col) => col.id);
  }

  get hiddenCount() {
    return this.config.columns.length - this.visibleColumns.length;
  }

  /** Visible column ids in their current order (getOrderedColumns(true)) */
  get orderedVisibleColumns() {
    return this.getOrderedColumns(true);
  }

  /** Classes of a header or body cell when vertical dividers are on */
  get dividerClass() {
    return this.verticalDividers
      ? 'border-l first:border-l-0 border-border/30'
      : '';
  }

  toggleColumn = (columnId: string) => {
    const visible = this.visibleColumns;
    if (!visible.includes(columnId)) {
      this.setVisible([...visible, columnId]);
    } else if (visible.length > 1) {
      this.setVisible(visible.filter((id) => id !== columnId));
    }
  };

  resetColumns = () => {
    this.setVisible(this.defaultVisibleColumns);
  };

  resetOrder = () => {
    this.setOrder(this.defaultColumnOrder);
  };

  reorderColumns = (startIndex: number, endIndex: number) => {
    const result = [...this.columnOrder];
    const [removed] = result.splice(startIndex, 1);
    if (removed === undefined) return;
    result.splice(endIndex, 0, removed);
    this.setOrder(result);
  };

  toggleVerticalDividers = () => {
    this.verticalDividers = !this.verticalDividers;
    this.persistValue('vertical_dividers', this.verticalDividers);
  };

  isColumnVisible = (columnId: string) =>
    this.visibleColumns.includes(columnId);

  getOrderedColumns = (onlyVisible = false) =>
    onlyVisible
      ? this.columnOrder.filter((id) => this.visibleColumns.includes(id))
      : this.columnOrder;
}

/**
 * Sort state of a list: `sortField` is a PocketBase-style sort string
 * (`-iid`), to be passed to `sortRecords`.
 */
export class ListSort {
  @tracked sortField: string;
  @tracked sortColumn: string | null = null;

  private readonly config: EntityColumnConfig;

  constructor(config: EntityColumnConfig) {
    this.config = config;
    this.sortField = config.defaultSort;
  }

  private fieldOf(columnId: string) {
    const column = this.config.columns.find((c) => c.id === columnId);
    return column?.sortable ? (column.sortField ?? columnId) : null;
  }

  /** Sort by a column: ascending first, the other direction on a second call */
  toggle = (columnId: string) => {
    const field = this.fieldOf(columnId);
    if (!field) return;
    if (this.sortColumn === columnId) {
      this.sortField = this.sortField.startsWith('-') ? field : `-${field}`;
    } else {
      this.sortColumn = columnId;
      this.sortField = field;
    }
  };

  direction = (columnId: string): SortDirection => {
    if (this.sortColumn !== columnId) return null;
    const field = this.fieldOf(columnId) ?? columnId;
    return this.sortField === field
      ? 'asc'
      : this.sortField === `-${field}`
        ? 'desc'
        : null;
  };
}
