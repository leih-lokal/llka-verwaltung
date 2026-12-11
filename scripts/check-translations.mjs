/* global Bun -- runs with bun, which parses the YAML without a dependency */
// Checks the translation files against each other and against the code:
// - every key exists in every locale
// - a message uses the same placeholders in every locale
// - every key the code names literally exists
//
// Keys are found in {{t "…"}}, (t "…"), intl.t('…') and translate('…'), and
// as any string literal with two or more dots that starts with a known
// namespace ('customers.filter.highlight-green'). Keys built at run time
// (`status.rental.${status}`, concat in templates) are not checked here.
//
// usage: bun scripts/check-translations.mjs
import { readdirSync, readFileSync } from 'node:fs';
import { join, relative } from 'node:path';

const root = new URL('..', import.meta.url).pathname;
const translationsDir = join(root, 'translations');
const sourceDir = join(root, 'app');

const flatten = (object, prefix = '', result = {}) => {
	for (const [key, value] of Object.entries(object)) {
		const path = prefix ? `${prefix}.${key}` : key;
		if (value !== null && typeof value === 'object') {
			flatten(value, path, result);
		} else {
			result[path] = String(value);
		}
	}
	return result;
};

const locales = Object.fromEntries(
	readdirSync(translationsDir)
		.filter((file) => /\.ya?ml$/.test(file))
		.map((file) => [
			file.replace(/\.ya?ml$/, ''),
			flatten(
				Bun.YAML.parse(
					readFileSync(
						join(translationsDir, file),
						'utf8',
					),
				),
			),
		]),
);
const localeNames = Object.keys(locales);
const allKeys = new Set(
	Object.values(locales).flatMap((messages) => Object.keys(messages)),
);
const namespaces = new Set([...allKeys].map((key) => key.split('.')[0]));
// Branches of the key tree ('status.rental'), used as prefixes for keys
// built at run time
const branches = new Set();
for (const key of allKeys) {
	const segments = key.split('.');
	for (let length = 1; length < segments.length; length++) {
		branches.add(segments.slice(0, length).join('.'));
	}
}

const problems = [];

// Keys missing in a locale
for (const locale of localeNames) {
	for (const key of allKeys) {
		if (!(key in locales[locale])) {
			problems.push(`missing in ${locale}: ${key}`);
		}
	}
}

// Placeholders: the argument names of a message ({name}, {count, plural, …}).
// Arguments open at even brace depth; odd depths are plural/select branch
// bodies (`one {item}`), whose text is not an argument name.
const placeholders = (message) => {
	const names = new Set();
	let depth = 0;
	for (let i = 0; i < message.length; i++) {
		if (message[i] === '{') {
			if (depth % 2 === 0) {
				const name = /^\{\s*(\w+)/.exec(
					message.slice(i),
				)?.[1];
				if (name) names.add(name);
			}
			depth++;
		} else if (message[i] === '}') {
			depth--;
		}
	}
	return [...names].sort().join(', ');
};
const [first, ...others] = localeNames;
for (const key of allKeys) {
	const expected = locales[first][key];
	if (expected === undefined) continue;
	for (const locale of others) {
		const message = locales[locale][key];
		if (
			message !== undefined &&
			placeholders(message) !== placeholders(expected)
		) {
			problems.push(
				`placeholders differ for ${key}: ${first} {${placeholders(expected)}}, ${locale} {${placeholders(message)}}`,
			);
		}
	}
}

// Keys named in the code
const sourceFiles = [];
const walk = (dir) => {
	for (const entry of readdirSync(dir, { withFileTypes: true })) {
		const path = join(dir, entry.name);
		if (entry.isDirectory()) walk(path);
		else if (/\.(gts|ts|gjs|js)$/.test(entry.name))
			sourceFiles.push(path);
	}
};
walk(sourceDir);

const SEGMENT = '[a-z0-9][a-z0-9_-]*';
const KEY = `${SEGMENT}(?:\\.${SEGMENT})+`;
const DEEP_KEY = `${SEGMENT}(?:\\.${SEGMENT}){2,}`;
const patterns = [
	new RegExp(`(?:\\{\\{~?|\\()t\\s+"(${KEY})"`, 'g'),
	new RegExp(`(?:intl\\.t|translate)\\(\\s*'(${KEY})'`, 'g'),
	new RegExp(`'(${DEEP_KEY})'`, 'g'),
];
let used = 0;
for (const file of sourceFiles) {
	const source = readFileSync(file, 'utf8');
	const found = new Set();
	for (const pattern of patterns) {
		for (const [, key] of source.matchAll(pattern)) {
			if (namespaces.has(key.split('.')[0])) found.add(key);
		}
	}
	used += found.size;
	for (const key of found) {
		if (!allKeys.has(key) && !branches.has(key)) {
			problems.push(
				`used but not defined: ${key} (${relative(root, file)})`,
			);
		}
	}
}

// Text headers of the list columns: keys built from a prefix and the column
// ids in app/lib/tables/header-columns.ts (bun loads the TypeScript)
const { TEXT_HEADER_COLUMNS, headerLabelKey } =
	await import('../app/lib/tables/header-columns.ts');
let headers = 0;
for (const [list, { ids }] of Object.entries(TEXT_HEADER_COLUMNS)) {
	for (const id of ids) {
		const key = headerLabelKey(list, id);
		headers++;
		if (!allKeys.has(key)) {
			problems.push(
				`header key not defined: ${key} (${list} column ${id})`,
			);
		}
	}
}

console.log(
	`${allKeys.size} keys in ${localeNames.join(', ')}; ${used} literal uses and ${headers} column headers checked`,
);
if (problems.length) {
	console.log(problems.join('\n'));
	process.exitCode = 1;
}
