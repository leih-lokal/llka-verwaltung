/**
 * Monthly statistics for the dashboard chart, computed from the mock db in
 * place of GET /api/stats (lib/api/stats.ts), and their chart form
 * (lib/utils/stats.ts)
 */
import { format, parseISO } from 'date-fns';
import { de } from 'date-fns/locale';
import type DbService from '@/services/db';

interface MonthlyStats {
  [month: string]: number;
}

export interface StatsResponse {
  new_customers_count: MonthlyStats;
  active_customers_count: MonthlyStats;
  rentals_count: MonthlyStats;
  total_items: MonthlyStats;
}

export interface ChartDataPoint {
  month: string;
  monthKey: string;
  activeCustomers: number;
  rentals: number;
  newCustomers: number;
  totalItems: number;
}

const monthOf = (value: string | undefined) => (value ?? '').slice(0, 7);

/** One entry per month from the earliest record to the current month */
export function computeStats(db: DbService): StatsResponse {
  const stats: StatsResponse = {
    new_customers_count: {},
    active_customers_count: {},
    rentals_count: {},
    total_items: {},
  };

  const starts = [
    ...db.customers.map((c) => monthOf(c.registered_on || c.created)),
    ...db.rentals.map((r) => monthOf(r.rented_on)),
    ...db.items.map((i) => monthOf(i.added_on || i.created)),
  ].filter((key) => /^\d{4}-\d{2}$/.test(key));
  if (starts.length === 0) return stats;

  const end = format(new Date(), 'yyyy-MM');
  const first = starts.reduce((a, b) => (a < b ? a : b));
  const cursor = parseISO(`${first}-01`);

  for (
    let key = first;
    key <= end;
    cursor.setMonth(cursor.getMonth() + 1), key = format(cursor, 'yyyy-MM')
  ) {
    const rentals = db.rentals.filter((r) => monthOf(r.rented_on) === key);
    stats.new_customers_count[key] = db.customers.filter(
      (c) => monthOf(c.registered_on || c.created) === key,
    ).length;
    stats.active_customers_count[key] = new Set(
      rentals.map((r) => r.customer),
    ).size;
    stats.rentals_count[key] = rentals.length;
    stats.total_items[key] = db.items.filter(
      (i) => monthOf(i.added_on || i.created) <= key,
    ).length;
  }

  return stats;
}

function formatMonthLabel(monthKey: string): string {
  try {
    return format(parseISO(`${monthKey}-01`), 'MMM yyyy', { locale: de });
  } catch {
    return monthKey;
  }
}

/** Chart rows for the last 2 years of data */
export function transformStatsForChart(stats: StatsResponse): ChartDataPoint[] {
  const now = new Date();
  const twoYearsAgo = new Date(now.getFullYear() - 2, now.getMonth(), 1);
  const cutoffKey = format(twoYearsAgo, 'yyyy-MM');

  const allMonths = new Set<string>([
    ...Object.keys(stats.new_customers_count),
    ...Object.keys(stats.active_customers_count),
    ...Object.keys(stats.rentals_count),
    ...Object.keys(stats.total_items),
  ]);

  return Array.from(allMonths)
    .sort()
    .filter((monthKey) => monthKey >= cutoffKey)
    .map((monthKey) => ({
      month: formatMonthLabel(monthKey),
      monthKey,
      activeCustomers: stats.active_customers_count[monthKey] || 0,
      rentals: stats.rentals_count[monthKey] || 0,
      newCustomers: stats.new_customers_count[monthKey] || 0,
      totalItems: stats.total_items[monthKey] || 0,
    }));
}
