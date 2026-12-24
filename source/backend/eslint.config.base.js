import js from "@eslint/js";
import tseslint from "typescript-eslint";

export default tseslint.config(
  js.configs.recommended,
  ...tseslint.configs.recommended,
  {
    ignores: ["dist/", "node_modules/"],
  },
  {
    rules: {
      complexity: ["warn", 10],
      "max-lines-per-function": [
        "warn",
        { max: 15, skipBlankLines: true, skipComments: true },
      ],
      "max-depth": ["warn", 3],
      "max-params": ["warn", 4],
      "@typescript-eslint/no-unused-vars": "error",
    },
  },
  {
    files: ["**/*.test.ts", "**/*.spec.ts"],
    rules: {
      "max-lines-per-function": "off",
    },
  },
);
