export default {
	extends: ['stylelint-config-standard'],
	rules: {
		// tailwind skips @import url(), the app then has no utilities
		'import-notation': 'string',
		// tailwind 4 directives
		'at-rule-no-unknown': [
			true,
			{ ignoreAtRules: ['theme', 'custom-variant', 'apply'] },
		],
		// @apply takes utility names, which are no css values
		'at-rule-prelude-no-invalid': [
			true,
			{ ignoreAtRules: ['apply'] },
		],
		// the system check keeps its custom properties in a :root of its own
		'no-duplicate-selectors': null,
	},
};
