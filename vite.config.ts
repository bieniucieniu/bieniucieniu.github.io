import solid from "@solidjs/vite-plugin";
import tailwindcss from "@tailwindcss/vite";
import { fileRoutes } from "filesystem-routing/vite";
import path from "path";
import { defineConfig } from "vite-plus";
import { spaPages } from "./plugins/spa-pages";
import { zigBuild } from "./plugins/zig-build";

export default defineConfig({
	staged: {
		"*": "vp check --fix",
	},
	fmt: {
		useTabs: true,
		tabWidth: 2,
		printWidth: 80,
		singleQuote: false,
		jsxSingleQuote: false,
		quoteProps: "as-needed",
		trailingComma: "all",
		semi: true,
		arrowParens: "always",
		bracketSameLine: false,
		bracketSpacing: true,
		ignorePatterns: ["dist/**", "game/**", "file-routes.d.ts"],
	},
	lint: {
		ignorePatterns: ["dist/**", "game/**"],
		options: {
			typeAware: true,
			typeCheck: true,
		},
		rules: {
			"@typescript-eslint/ban-types": "off",
			"no-cond-assign": "off",
			// `void store.x` is how the xyflow components track a value.
			"typescript/no-meaningless-void-operator": "off",
		},
	},
	plugins: [
		// Also compile the `?pick=` route modules that fileRoutes emits.
		solid({ extensions: [".jsx", ".tsx"] }),
		fileRoutes({ dir: "src/routes", types: true }),
		tailwindcss(),
		zigBuild({ cwd: "game" }),
		spaPages({ dir: "src/routes" }),
	],
	resolve: {
		alias: {
			"@": path.resolve(__dirname, "./src"),
		},
	},
	// One copy of @ui-sdk/core for the app and @ui-sdk/solid.
	optimizeDeps: {
		exclude: ["@ui-sdk/core"],
	},
	server: {
		port: 3000,
	},
	build: {
		target: "esnext",
	},
});
