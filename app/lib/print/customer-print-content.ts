/**
 * Customer Print Content Component
 * Generates the HTML content for printing customer details
 * Follows print standards: no fills, borders/outlines only, proper margins
 */

import { formatDate } from '@/lib/utils/formatting';
import {
  RentalStatus,
  type Customer,
  type RentalExpanded,
  type ReservationExpanded,
} from '@/types';
import { calculateRentalStatus } from '@/lib/utils/formatting';
import { getRentalStatusLabel } from '@/lib/constants/statuses';
import { escapeHtml } from '@/lib/utils/html-escape';
import { currentLocale, translate } from '@/lib/i18n';

const tr = (key: string, values?: Record<string, string | number>) =>
  translate(`customers.print.${key}`, values);

interface CustomerPrintContentProps {
  customer: Customer;
  rentals: RentalExpanded[];
  reservations: ReservationExpanded[];
}

export function generateCustomerPrintContent({
  customer,
  rentals,
  reservations,
}: CustomerPrintContentProps): string {
  const activeRentals = rentals.filter((r) => !r.returned_on);
  const overdueRentals = activeRentals.filter((r) => {
    const status = calculateRentalStatus(r);
    return status === RentalStatus.Overdue;
  });
  const openReservations = reservations.filter((r) => !r.done);

  // Generate active rentals HTML
  const activeRentalsHtml =
    activeRentals.length > 0
      ? activeRentals
          .map((rental) => {
            const status = calculateRentalStatus(rental);
            const itemCount = rental.expand?.items?.length || 0;

            return `
      <tr>
        <td style="padding: 8px 10px; border-bottom: 1px solid #333;">
          ${formatDate(rental.rented_on)}
        </td>
        <td style="padding: 8px 10px; border-bottom: 1px solid #333;">
          ${formatDate(rental.expected_on)}
        </td>
        <td style="padding: 8px 10px; border-bottom: 1px solid #333; text-align: center;">
          ${tr('item-count', { count: itemCount })}
        </td>
        <td style="padding: 8px 10px; border-bottom: 1px solid #333;">
          <strong ${status === RentalStatus.Overdue ? 'style="color: #d32f2f;"' : ''}>${getRentalStatusLabel(status)}</strong>
        </td>
      </tr>
    `;
          })
          .join('')
      : '<tr><td colspan="4" style="padding: 12px; text-align: center; color: #666;">' +
        tr('no-active-rentals') +
        '</td></tr>';

  // Generate open reservations HTML
  const openReservationsHtml =
    openReservations.length > 0
      ? openReservations
          .map((reservation) => {
            const items = reservation.expand?.items || [];
            const firstItem = items[0];
            const additionalCount = items.length - 1;

            return `
      <tr>
        <td style="padding: 8px 10px; border-bottom: 1px solid #333;">
          ${formatDate(reservation.pickup)}
        </td>
        <td style="padding: 8px 10px; border-bottom: 1px solid #333;">
          ${
            firstItem
              ? `
            <span style="font-family: monospace; font-weight: 600;">#${String(firstItem.iid).padStart(4, '0')}</span>
            ${escapeHtml(firstItem.name)}
            ${additionalCount > 0 ? `<span style="font-size: 0.9em;"> +${additionalCount}</span>` : ''}
          `
              : '—'
          }
        </td>
        <td style="padding: 8px 10px; border-bottom: 1px solid #333;">
          ${reservation.comments ? escapeHtml(reservation.comments) : '—'}
        </td>
      </tr>
    `;
          })
          .join('')
      : '<tr><td colspan="3" style="padding: 12px; text-align: center; color: #666;">' +
        tr('no-open-reservations') +
        '</td></tr>';

  // Generate rental history HTML
  const rentalHistoryHtml =
    rentals.length > 0
      ? rentals
          .slice(0, 10)
          .map((rental) => {
            const status = calculateRentalStatus(rental);
            const itemCount = rental.expand?.items?.length || 0;

            return `
      <tr>
        <td style="padding: 6px 10px; border-bottom: 1px solid #ddd; font-size: 10pt;">
          ${formatDate(rental.rented_on)}
        </td>
        <td style="padding: 6px 10px; border-bottom: 1px solid #ddd; font-size: 10pt;">
          ${rental.returned_on ? formatDate(rental.returned_on) : '—'}
        </td>
        <td style="padding: 6px 10px; border-bottom: 1px solid #ddd; text-align: center; font-size: 10pt;">
          ${itemCount}
        </td>
        <td style="padding: 6px 10px; border-bottom: 1px solid #ddd; font-size: 10pt;">
          ${getRentalStatusLabel(status)}
        </td>
      </tr>
    `;
          })
          .join('')
      : '<tr><td colspan="4" style="padding: 12px; text-align: center; color: #666; font-size: 10pt;">' +
        tr('no-rentals') +
        '</td></tr>';

  return `
    <!DOCTYPE html>
    <html lang="${currentLocale()}">
    <head>
      <meta charset="UTF-8">
      <title>${tr('title')} - ${escapeHtml(customer.firstname)} ${escapeHtml(customer.lastname)}</title>
      <style>
        * {
          box-sizing: border-box;
        }

        @page {
          margin: 20mm;
          size: A4;
        }

        body {
          font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, 'Helvetica Neue', Arial, sans-serif;
          line-height: 1.5;
          color: #000;
          max-width: 100%;
          margin: 0;
          padding: 0;
          font-size: 11pt;
        }

        .header {
          text-align: center;
          border-bottom: 2px solid #000;
          padding-bottom: 15px;
          margin-bottom: 20px;
        }

        .header h1 {
          margin: 0 0 5px 0;
          font-size: 22pt;
          font-weight: bold;
        }

        .header .subtitle {
          font-size: 10pt;
        }

        .section {
          margin-bottom: 18px;
          page-break-inside: avoid;
        }

        .section-title {
          font-size: 11pt;
          font-weight: 600;
          border-bottom: 1px solid #000;
          padding-bottom: 5px;
          margin-bottom: 10px;
        }

        .customer-box {
          border: 2px solid #000;
          padding: 12px;
          margin-bottom: 15px;
        }

        .customer-id {
          font-family: monospace;
          font-weight: 600;
          font-size: 12pt;
        }

        .customer-name {
          font-size: 14pt;
          font-weight: 600;
          margin: 5px 0;
        }

        .customer-details {
          font-size: 10pt;
          margin-top: 8px;
        }

        .stats-grid {
          display: grid;
          grid-template-columns: repeat(3, 1fr);
          gap: 10px;
          margin-bottom: 15px;
        }

        .stat-box {
          border: 1px solid #333;
          padding: 10px;
          text-align: center;
        }

        .stat-label {
          font-size: 9pt;
          margin-bottom: 3px;
        }

        .stat-value {
          font-weight: 600;
          font-size: 18pt;
        }

        .info-grid {
          display: grid;
          grid-template-columns: 1fr 1fr;
          gap: 8px;
        }

        .info-item {
          display: flex;
          padding: 6px 0;
        }

        .info-label {
          font-size: 9pt;
          font-weight: 600;
          width: 130px;
          flex-shrink: 0;
        }

        .info-value {
          font-size: 10pt;
        }

        table {
          width: 100%;
          border-collapse: collapse;
          margin-top: 8px;
        }

        th {
          padding: 8px 10px;
          text-align: left;
          font-weight: 600;
          font-size: 10pt;
          border-top: 2px solid #000;
          border-bottom: 2px solid #000;
        }

        th:last-child {
          text-align: right;
        }

        .alert-box {
          border: 2px solid #d32f2f;
          background: #fff;
          padding: 10px;
          margin-bottom: 15px;
        }

        .alert-title {
          font-weight: 600;
          margin-bottom: 5px;
          font-size: 11pt;
        }

        .note-box {
          border: 1px solid #000;
          padding: 10px;
          margin-top: 8px;
        }

        .note-label {
          font-weight: 600;
          margin-bottom: 5px;
        }

        .footer {
          margin-top: 25px;
          padding-top: 12px;
          border-top: 1px solid #000;
          text-align: center;
          font-size: 9pt;
        }

        @media print {
          body {
            -webkit-print-color-adjust: exact;
            print-color-adjust: exact;
          }

          .no-print {
            display: none;
          }
        }
      </style>
    </head>
    <body>
      <div class="header">
        <h1>${tr('title')}</h1>
        <div class="subtitle">leih.lokal Karlsruhe</div>
      </div>

      <div class="section">
        <div class="customer-box">
          <div class="customer-id">#${String(customer.iid).padStart(4, '0')}</div>
          <div class="customer-name">${escapeHtml(customer.firstname)} ${escapeHtml(customer.lastname)}</div>
          <div class="customer-details">
            ${customer.email ? `📧 ${escapeHtml(customer.email)}<br>` : ''}
            ${customer.phone ? `📞 ${escapeHtml(customer.phone)}<br>` : ''}
            ${customer.street ? `📍 ${escapeHtml(customer.street)}, ${escapeHtml(customer.postal_code)} ${escapeHtml(customer.city)}` : ''}
          </div>
        </div>

        <div class="stats-grid">
          <div class="stat-box">
            <div class="stat-label">${tr('active-rentals')}</div>
            <div class="stat-value">${activeRentals.length}</div>
          </div>
          <div class="stat-box">
            <div class="stat-label">${tr('total-rentals')}</div>
            <div class="stat-value">${rentals.length}</div>
          </div>
          <div class="stat-box">
            <div class="stat-label">${tr('open-reservations')}</div>
            <div class="stat-value">${openReservations.length}</div>
          </div>
        </div>
      </div>

      ${
        overdueRentals.length > 0
          ? `
        <div class="section">
          <div class="alert-box">
            <div class="alert-title">⚠️ ${tr('overdue-title', { count: overdueRentals.length })}</div>
            <div>${tr('overdue-hint')}</div>
          </div>
        </div>
      `
          : ''
      }

      ${
        customer.remark
          ? `
        <div class="section">
          <div class="note-box">
            <div class="note-label">⚠️ ${tr('remark')}</div>
            <div>${escapeHtml(customer.remark)}</div>
          </div>
        </div>
      `
          : ''
      }

      <div class="section">
        <div class="section-title">${tr('info')}</div>
        <div class="info-grid">
          <div class="info-item">
            <span class="info-label">${tr('registered-on')}</span>
            <span class="info-value">${formatDate(customer.registered_on)}</span>
          </div>
          ${
            customer.renewed_on
              ? `
            <div class="info-item">
              <span class="info-label">${tr('renewed-on')}</span>
              <span class="info-value">${formatDate(customer.renewed_on)}</span>
            </div>
          `
              : ''
          }
          <div class="info-item">
            <span class="info-label">${tr('newsletter')}</span>
            <span class="info-value">${translate(customer.newsletter ? 'common.yes' : 'common.no')}</span>
          </div>
        </div>
      </div>

      ${
        activeRentals.length > 0
          ? `
        <div class="section">
          <div class="section-title">${tr('active-rentals')} (${activeRentals.length})</div>
          <table>
            <thead>
              <tr>
                <th>${tr('rented-on')}</th>
                <th>${tr('expected-on')}</th>
                <th style="text-align: center;">${tr('items')}</th>
                <th>${tr('status')}</th>
              </tr>
            </thead>
            <tbody>
              ${activeRentalsHtml}
            </tbody>
          </table>
        </div>
      `
          : ''
      }

      ${
        openReservations.length > 0
          ? `
        <div class="section">
          <div class="section-title">${tr('open-reservations')} (${openReservations.length})</div>
          <table>
            <thead>
              <tr>
                <th>${tr('pickup')}</th>
                <th>${tr('items')}</th>
                <th>${tr('comment')}</th>
              </tr>
            </thead>
            <tbody>
              ${openReservationsHtml}
            </tbody>
          </table>
        </div>
      `
          : ''
      }

      ${
        rentals.length > 0
          ? `
        <div class="section">
          <div class="section-title">${tr('history-title')}</div>
          <table>
            <thead>
              <tr>
                <th style="font-size: 9pt;">${tr('rented-on')}</th>
                <th style="font-size: 9pt;">${tr('returned-on')}</th>
                <th style="text-align: center; font-size: 9pt;">${tr('items')}</th>
                <th style="font-size: 9pt;">${tr('status')}</th>
              </tr>
            </thead>
            <tbody>
              ${rentalHistoryHtml}
            </tbody>
          </table>
          ${rentals.length > 10 ? `<p style="font-size: 9pt; text-align: center; margin-top: 8px;">${tr('history-limited', { count: rentals.length })}</p>` : ''}
        </div>
      `
          : ''
      }

      <div class="footer">
        <p>${tr('printed-on', { date: new Date().toLocaleDateString(currentLocale(), { day: '2-digit', month: 'long', year: 'numeric', hour: '2-digit', minute: '2-digit' }) })}</p>
        <p>${tr('internal')}</p>
      </div>
    </body>
    </html>
  `;
}
