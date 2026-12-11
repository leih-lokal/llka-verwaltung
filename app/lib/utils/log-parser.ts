/**
 * Utility functions for parsing log entries
 */

import { translate } from '@/lib/i18n';
import type { LogEntry } from '@/types';

export interface ParsedRestRequest {
	endpoint: string;
	queryParams: Record<string, string>;
	queryString: string;
	statusCode?: number;
	statusText?: string;
	title?: string;
}

/**
 * Check if a log entry is a REST request
 */
export function isRestRequest(log: LogEntry): boolean {
	return !!(log.data?.method && log.data?.type === 'request');
}

/**
 * Parse REST request message to extract endpoint and query parameters
 * Example: "GET /api/collections/customer?page=1&perPage=50"
 *   → { endpoint: "/api/collections/customer", queryParams: { page: "1", perPage: "50" } }
 */
export function parseRestRequestMessage(message: string): ParsedRestRequest {
	const result: ParsedRestRequest = {
		endpoint: '',
		queryParams: {},
		queryString: '',
	};

	try {
		// Extract the URL part after the HTTP method
		// Pattern: "METHOD /path?query"
		const urlMatch = message.match(/^[A-Z]+\s+(.+?)(?:\s|$)/);
		if (!urlMatch) {
			result.endpoint = message;
			return result;
		}

		const urlPart = urlMatch[1];

		// Split endpoint and query string
		const [endpoint, queryString] = urlPart.split('?');
		result.endpoint = endpoint;
		result.queryString = queryString || '';

		// Parse query parameters
		if (queryString) {
			const params = new URLSearchParams(queryString);
			params.forEach((value, key) => {
				result.queryParams[key] = value;
			});
		}
	} catch (error) {
		console.error('Error parsing REST request message:', error);
		result.endpoint = message;
	}

	return result;
}

/**
 * Extract status code from log data or message
 * Looks for patterns like "200", "404 Not Found", etc.
 */
export function extractStatusCode(
	data: LogEntry['data'],
	message: string,
): { statusCode?: number; statusText?: string } {
	// Check data object first
	if (data && typeof data === 'object') {
		// Try common field names
		const statusFromData =
			data.status || data.statusCode || data.code;

		if (typeof statusFromData === 'number') {
			return {
				statusCode: statusFromData,
				statusText: getStatusText(statusFromData),
			};
		}
	}

	// Try to extract from message
	// Look for patterns like "200", "404 Not Found", etc.
	const statusMatch = message.match(/\b([1-5]\d{2})\b/);
	if (statusMatch) {
		const code = parseInt(statusMatch[1], 10);
		return {
			statusCode: code,
			statusText: getStatusText(code),
		};
	}

	return {};
}

/**
 * Get human-readable status text for HTTP status codes
 */
function getStatusText(code: number): string {
	const statusTexts: Record<number, string> = {
		200: 'OK',
		201: 'Created',
		204: 'No Content',
		400: 'Bad Request',
		401: 'Unauthorized',
		403: 'Forbidden',
		404: 'Not Found',
		409: 'Conflict',
		422: 'Unprocessable Entity',
		500: 'Internal Server Error',
		502: 'Bad Gateway',
		503: 'Service Unavailable',
	};

	return statusTexts[code] || '';
}

/**
 * Get color class for status code
 */
export function getStatusCodeColor(code: number): string {
	if (code >= 200 && code < 300) return 'text-green-600';
	if (code >= 300 && code < 400) return 'text-yellow-600';
	if (code >= 400 && code < 500) return 'text-orange-600';
	if (code >= 500) return 'text-red-600';
	return 'text-gray-600';
}

/**
 * Format query parameters for display
 * Truncates long values and shows count if many params
 */
export function formatQueryParams(
	params: Record<string, string>,
	maxLength = 50,
): string {
	const entries = Object.entries(params);

	if (entries.length === 0) {
		return translate('common.none');
	}

	const formatted = entries.map(([key, value]) => {
		const truncated =
			value.length > maxLength
				? value.substring(0, maxLength) + '...'
				: value;
		return `${key}=${truncated}`;
	});

	return formatted.join(', ');
}

/**
 * Generate a human-readable title for a REST request based on context
 */
export function generateRequestTitle(
	method: string,
	endpoint: string,
	statusCode?: number,
): string {
	const isSuccess = statusCode && statusCode >= 200 && statusCode < 300;
	const isError = statusCode && statusCode >= 400;

	// Auth endpoints
	if (
		endpoint.includes('/auth-refresh') ||
		endpoint.includes('auth-refresh')
	) {
		return isSuccess
			? translate('logs.request.auth-refreshed')
			: translate('logs.request.auth-refresh-failed');
	}
	if (
		endpoint.includes('/auth-with-password') ||
		endpoint.includes('auth-with-password')
	) {
		return isSuccess
			? translate('logs.request.signed-in')
			: translate('logs.request.sign-in-failed');
	}
	if (endpoint.includes('/request-verification')) {
		return translate('logs.request.verification-requested');
	}
	if (endpoint.includes('/confirm-verification')) {
		return isSuccess
			? translate('logs.request.email-verified')
			: translate('logs.request.verification-failed');
	}

	// Collection operations
	const collectionMatch = endpoint.match(/\/api\/collections\/(\w+)/);
	if (collectionMatch) {
		const collection = collectionMatch[1];
		const collectionName = getCollectionDisplayName(collection);

		// Check if it's a records endpoint
		if (endpoint.includes('/records')) {
			// Single record operations (has ID after /records/)
			const recordIdMatch = endpoint.match(
				/\/records\/([a-zA-Z0-9]+)/,
			);

			if (recordIdMatch) {
				// Operations on specific record
				switch (method) {
					case 'GET':
						return translate(
							'logs.request.record-fetched',
							{
								name: collectionName,
							},
						);
					case 'PATCH':
					case 'PUT':
						return isSuccess
							? translate(
									'logs.request.record-updated',
									{
										name: collectionName,
									},
								)
							: translate(
									'logs.request.record-update-failed',
									{
										name: collectionName,
									},
								);
					case 'DELETE':
						return isSuccess
							? translate(
									'logs.request.record-deleted',
									{
										name: collectionName,
									},
								)
							: translate(
									'logs.request.record-delete-failed',
									{
										name: collectionName,
									},
								);
					default:
						return `${collectionName} ${method}`;
				}
			} else {
				// List/Create operations
				switch (method) {
					case 'GET':
						return translate(
							'logs.request.list-fetched',
							{
								name: collectionName,
							},
						);
					case 'POST':
						return isSuccess
							? translate(
									'logs.request.record-created',
									{
										name: collectionName,
									},
								)
							: translate(
									'logs.request.record-create-failed',
									{
										name: collectionName,
									},
								);
					default:
						return `${collectionName} ${method}`;
				}
			}
		}

		return `${collectionName} ${method}`;
	}

	// Logs endpoint
	if (endpoint.includes('/api/logs')) {
		return translate('logs.request.logs-fetched');
	}

	// Realtime/subscriptions
	if (endpoint.includes('/realtime') || endpoint.includes('/subscribe')) {
		return translate('logs.request.realtime');
	}

	// Files/storage
	if (endpoint.includes('/files/') || endpoint.includes('/api/files')) {
		switch (method) {
			case 'GET':
				return translate('logs.request.file-fetched');
			case 'POST':
				return isSuccess
					? translate(
							'logs.request.file-uploaded',
						)
					: translate(
							'logs.request.file-upload-failed',
						);
			case 'DELETE':
				return isSuccess
					? translate('logs.request.file-deleted')
					: translate(
							'logs.request.file-delete-failed',
						);
			default:
				return translate('logs.request.file-other', {
					method,
				});
		}
	}

	// Generic fallback based on method and status
	if (isError) {
		return translate('logs.request.failed', { method });
	}

	return translate('logs.request.other', { method });
}

/**
 * Get display name for PocketBase collection
 */
function getCollectionDisplayName(collection: string): string {
	const displayKeys: Record<string, string> = {
		customer: 'logs.collection.customer',
		customers: 'logs.collection.customer',
		item: 'logs.collection.item',
		items: 'logs.collection.items',
		rental: 'logs.collection.rental',
		rentals: 'logs.collection.rentals',
		reservation: 'logs.collection.reservation',
		reservations: 'logs.collection.reservations',
		note: 'logs.collection.note',
		notes: 'logs.collection.note',
		log: 'logs.collection.log',
		logs: 'logs.collection.log',
		users: 'logs.collection.user',
		user: 'logs.collection.user',
	};

	const key = displayKeys[collection.toLowerCase()];
	return key ? translate(key) : collection;
}
