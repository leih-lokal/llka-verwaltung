/**
 * Stats data transformation utilities
 * Transforms PocketBase stats API response to chart-friendly format
 */

import { format, parseISO } from 'date-fns';
import type { StatsResponse } from '@/lib/api/stats';
import { dateFnsLocale } from '@/lib/i18n';

export interface ChartDataPoint {
  month: string; // Formatted month label (e.g., "Jan 2024")
  monthKey: string; // Original month key (e.g., "2024-01")
  activeCustomers: number;
  rentals: number;
  newCustomers: number;
  totalItems: number;
}

/**
 * Formats a month key (YYYY-MM) to a readable label
 */
function formatMonthLabel(monthKey: string): string {
  try {
    // the backend sends YYYY-MM-01, older versions YYYY-MM
    const date = parseISO(`${monthKey.slice(0, 7)}-01`);
    // Format as "Jan 2024" in German locale
    return format(date, 'MMM yyyy', { locale: dateFnsLocale() });
  } catch {
    return monthKey;
  }
}

/**
 * Transforms stats API response to Recharts-compatible format
 * Filters to only show the last 2 years of data
 */
export function transformStatsForChart(stats: StatsResponse): ChartDataPoint[] {
  // Calculate cutoff date (2 years ago)
  const now = new Date();
  const twoYearsAgo = new Date(now.getFullYear() - 2, now.getMonth(), 1);
  const cutoffKey = format(twoYearsAgo, 'yyyy-MM');

  // Get all unique month keys from all series
  const allMonths = new Set<string>();

  Object.keys(stats.new_customers_count).forEach((m) => allMonths.add(m));
  Object.keys(stats.active_customers_count).forEach((m) => allMonths.add(m));
  Object.keys(stats.rentals_count).forEach((m) => allMonths.add(m));
  Object.keys(stats.total_items).forEach((m) => allMonths.add(m));

  // Sort months chronologically and filter to last 2 years
  const sortedMonths = Array.from(allMonths)
    .sort()
    .filter((monthKey) => monthKey >= cutoffKey);

  // Transform to chart data points
  return sortedMonths.map((monthKey) => ({
    month: formatMonthLabel(monthKey),
    monthKey,
    activeCustomers: stats.active_customers_count[monthKey] || 0,
    rentals: stats.rentals_count[monthKey] || 0,
    newCustomers: stats.new_customers_count[monthKey] || 0,
    totalItems: stats.total_items[monthKey] || 0,
  }));
}
