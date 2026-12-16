import { copyFile, mkdir } from "node:fs/promises";
import path from "node:path";
import type { Plugin, ResolvedConfig } from "vite-plus";

export type SpaPagesOptions = {
	/** Client routes to give their own page, e.g. `["/projects"]`. */
	routes: string[];
};

/**
 * Static hosts without rewrites (GitHub Pages) only serve files that exist, so
 * a reload on `/projects` 404s. After the build this copies `index.html` to
 * `<route>/index.html` for each route, and to `404.html` so unknown paths
 * still load the app (and its not-found page). The client router renders the
 * route; the HTML itself is the same app shell everywhere.
 */
export function spaPages(opts: SpaPagesOptions): Plugin {
	let config: ResolvedConfig;

	return {
		name: "spa-pages",
		apply: "build",

		configResolved(resolved) {
			config = resolved;
		},

		async closeBundle() {
			const outDir = path.resolve(config.root, config.build.outDir);
			const index = path.join(outDir, "index.html");
			const targets = [
				"404.html",
				...opts.routes
					.map((r) => r.replace(/^\/+|\/+$/g, ""))
					.filter(Boolean)
					.map((r) => path.join(r, "index.html")),
			];
			for (const target of targets) {
				const file = path.join(outDir, target);
				await mkdir(path.dirname(file), { recursive: true });
				await copyFile(index, file);
			}
			config.logger.info(`spa-pages: wrote ${targets.join(", ")}`);
		},
	};
}
