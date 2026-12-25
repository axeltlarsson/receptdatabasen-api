const js = require('@eslint/js');
const globals = require('globals');

module.exports = [
  { ignores: ['dist', 'elm*.js', 'elm-stuff', '.parcel-cache'] },
  js.configs.recommended,
  { files: ['src/**/*.js'], languageOptions: { globals: globals.browser } },
  { files: ['*.js', '.*.js'], languageOptions: { sourceType: 'commonjs', globals: globals.node } },
];
