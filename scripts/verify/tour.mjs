/* global document, location, getComputedStyle -- page.evaluate callbacks run in the browser */
// Logs in and visits every page of the running app in headless Chrome:
// each list must show its rows, a row must open its sheet, Escape must close
// it, and no page may log a console error. Needs the dev server and a seeded
// development backend (scripts/seed-dev.mjs).
//
// usage: node scripts/verify/tour.mjs [app url] [backend url] [email] [password]
// CHROME_PATH overrides the browser binary.
import puppeteer from 'puppeteer-core';

const [
	base = 'http://127.0.0.1:4320',
	backend = 'http://127.0.0.1:8091',
	email = 'dev@leihlokal.test',
	password = 'devpassword123',
] = process.argv.slice(2);

const browser = await puppeteer.launch({
	executablePath:
		process.env.CHROME_PATH ??
		'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
	headless: 'new',
});
const page = await browser.newPage();
const errors = [];
const failures = [];
page.on('pageerror', (error) => errors.push(error.message));
page.on('console', (message) => {
	if (message.type() === 'error')
		errors.push(message.text().slice(0, 400));
});
await page.setViewport({ width: 1440, height: 900 });
const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

const fill = async (selector, text) => {
	await page.focus(selector);
	await page.evaluate(() => document.activeElement.select());
	await page.keyboard.press('Backspace');
	await page.type(selector, text);
};

await page.goto(`${base}/login`, { waitUntil: 'networkidle2' });
// the root of the login page is a tailwind grid; without tailwind it is a block
const styled = await page.evaluate(
	() =>
		getComputedStyle(document.querySelector('.grid')).display ===
		'grid',
);
if (!styled) failures.push('stylesheet: tailwind utilities are missing');
await fill('#serverUrl', backend);
await fill('#username', email);
await fill('#password', password);
const loginStart = Date.now();
await page.keyboard.press('Enter');
await page.waitForFunction(() => location.pathname === '/dashboard', {
	timeout: 8000,
});
console.log(`login: ${Date.now() - loginStart} ms`);
await page.waitForSelector('nav a');

// list pages: minimum rows of the seeded backend
const lists = { customers: 7, items: 50, rentals: 6, reservations: 2 };

for (const [name, minimum] of Object.entries(lists)) {
	const start = Date.now();
	await page.evaluate((route) => {
		[...document.querySelectorAll('nav a')]
			.find((link) =>
				link
					.getAttribute('href')
					?.endsWith(`/${route}`),
			)
			.click();
	}, name);
	await page
		.waitForFunction(
			(count) =>
				document.querySelectorAll('tbody tr').length >=
				count,
			{ timeout: 5000 },
			minimum,
		)
		.catch(() => failures.push(`${name}: rows did not load`));
	const rows = await page.$$eval('tbody tr', (all) => all.length);
	console.log(`${name}: ${rows} rows after ${Date.now() - start} ms`);

	const open = Date.now();
	await page.evaluate(() => document.querySelector('tbody tr')?.click());
	await page
		.waitForSelector(
			'[data-slot="sheet-content"][data-state="open"]',
			{
				timeout: 3000,
			},
		)
		.then(() =>
			console.log(
				`${name}: sheet after ${Date.now() - open} ms`,
			),
		)
		.catch(() => failures.push(`${name}: sheet did not open`));
	await wait(600);
	await page.keyboard.press('Escape');
	await wait(600);
	const stillOpen = await page.$$eval(
		'[data-slot="sheet-content"][data-state="open"]',
		(all) => all.length,
	);
	if (stillOpen) failures.push(`${name}: sheet still open after Escape`);
}

// every other page must render content
const pages = [
	'/dashboard',
	'/bookings',
	'/overdue',
	'/items/analytics',
	'/system-check',
	'/logs',
	'/settings',
	'/label-designer',
];

for (const path of pages) {
	await page.goto(base + path, { waitUntil: 'networkidle2' });
	await wait(300);
	const state = await page.evaluate(() => ({
		path: location.pathname,
		text:
			document.querySelector('main')?.innerText.trim()
				.length ?? 0,
	}));
	if (state.path !== path)
		failures.push(`${path}: ended at ${state.path}`);
	if (state.text === 0) failures.push(`${path}: empty page`);
	console.log(`${path}: ${state.text} characters`);
}

await browser.close();

for (const error of errors) failures.push(`console: ${error}`);
if (failures.length) {
	console.log('FAILURES');
	for (const failure of failures) console.log(`  ${failure}`);
} else {
	console.log('ALL PASS');
}
process.exitCode = failures.length ? 1 : 0;
