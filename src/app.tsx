import { createRouter, intentPreload } from "@solidjs/router";
import { lazy, Loading } from "solid-js";
import Layout from "@/components/layout";
import Home from "@/routes";
import NotFound from "@/routes/[...404]";
import Experience from "@/routes/experience";
import Projects from "@/routes/projects";

const Router = createRouter({
	routes: [
		{ path: "/", component: Home },
		{ path: "/experience", component: Experience },
		{ path: "/projects", component: Projects },
		{ path: "/libs", component: lazy(() => import("@/routes/libs")) },
		{ path: "*404", component: NotFound },
	],
	preloadLinks: intentPreload(),
});

export default function App() {
	return (
		<Router>
			{(props) => (
				<Layout>
					<Loading>{props.children}</Loading>
				</Layout>
			)}
		</Router>
	);
}
