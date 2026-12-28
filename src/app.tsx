import { createRouter, intentPreload } from "@solidjs/router";
import { fileRoutes } from "@solidjs/router/fs";
import { Loading } from "solid-js";
import { pageRoutes } from "virtual:file-routes";
import Layout from "@/components/layout";
import { createChicks } from "./lib/chicks";

const Router = createRouter({
	routes: fileRoutes(pageRoutes),
	preloadLinks: intentPreload(),
});

export default function App() {
	const game = createChicks();
	return (
		<>
			<canvas
				ref={(it) => game.load(it)}
				aria-hidden="true"
				tabindex={-1}
				class="fixed inset-0 w-full h-full -z-1 pointer-events-none"
				style={{
					"image-rendering": "pixelated",
				}}
			/>
			<Router>
				{(props) => (
					<Layout game={game}>
						<Loading>{props.children}</Loading>
					</Layout>
				)}
			</Router>
		</>
	);
}
