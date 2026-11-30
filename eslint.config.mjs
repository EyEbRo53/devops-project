// Kept free of imports so it works without a root node_modules folder.
// The ESLint package itself is installed in backend/.

const rules = {
  "no-undef": "error",
  "no-unused-vars": ["error", { args: "none" }],
  "no-unreachable": "error",
  "no-dupe-keys": "error",
  "no-redeclare": "error",
  "no-var": "error",
  "prefer-const": "error",
  eqeqeq: "error",
};

const nodeGlobals = {
  require: "readonly",
  module: "writable",
  process: "readonly",
  console: "readonly",
  URL: "readonly",
};

const jestGlobals = {
  describe: "readonly",
  test: "readonly",
  expect: "readonly",
  jest: "readonly",
  beforeEach: "readonly",
  afterEach: "readonly",
};

const browserGlobals = {
  document: "readonly",
  window: "readonly",
  navigator: "readonly",
  fetch: "readonly",
  console: "readonly",
};

export default [
  {
    ignores: ["**/node_modules/", "**/coverage/"],
  },
  {
    files: ["backend/src/**/*.js"],
    languageOptions: { sourceType: "commonjs", globals: nodeGlobals },
    rules: rules,
  },
  {
    files: ["backend/tests/**/*.js"],
    languageOptions: { sourceType: "commonjs", globals: { ...nodeGlobals, ...jestGlobals } },
    rules: rules,
  },
  {
    files: ["frontend/**/*.js"],
    languageOptions: { sourceType: "script", globals: browserGlobals },
    rules: rules,
  },
];
