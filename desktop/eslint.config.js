import reactHooks from 'eslint-plugin-react-hooks';
import { defineConfig } from 'eslint/config';
import tseslint from 'typescript-eslint';

export default defineConfig(
  { ignores: ['dist', 'release', 'test-results', 'qa-report', 'scripts'] },
  ...tseslint.configs.strictTypeChecked,
  reactHooks.configs.flat.recommended,
  {
    languageOptions: { parserOptions: { projectService: { allowDefaultProject: ['eslint.config.js'] } } },
    rules: {
      '@typescript-eslint/restrict-template-expressions': ['error', { allowNumber: true }],
      '@typescript-eslint/no-confusing-void-expression': ['error', { ignoreArrowShorthand: true }],
      '@typescript-eslint/no-misused-promises': ['error', { checksVoidReturn: { attributes: false } }],
    },
  },
  // A missing reply must fail the test anyway.
  { files: ['qa/**'], rules: { '@typescript-eslint/no-non-null-assertion': 'off' } },
  // Playwright fixtures receive a function that happens to be called "use".
  { files: ['e2e/**', 'qa/**'], rules: { 'react-hooks/rules-of-hooks': 'off' } },
);
