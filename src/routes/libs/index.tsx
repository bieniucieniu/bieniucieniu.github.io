import { type Component, For, onSettled } from "solid-js";
import { Page, Section } from "@/components/layout";
import { TextLink } from "@/components/text-link";
import MotionDemo from "@/demos/motion";
import TiptapDemo from "@/demos/tiptap";
import XyflowDemo from "@/demos/xyflow";

type Lib = {
	slug: string;
	title: string;
	description: string;
	Demo: Component;
};

const repo = "https://github.com/bieniucieniu/solidx";

const libs: Lib[] = [
	{
		slug: "tiptap",
		title: "@solidx/kit/tiptap",
		description: "Tiptap editor bindings that follow the @tiptap/react API.",
		Demo: TiptapDemo,
	},
	{
		slug: "xyflow",
		title: "@solidx/kit/xyflow",
		description:
			"Node-based graph editor on @xyflow/system, with the graph held in a Solid store.",
		Demo: XyflowDemo,
	},
	{
		slug: "motion",
		title: "@solidx/kit/motion",
		description:
			"Solid lifecycle around the vanilla motion API, with props that match Motion for React.",
		Demo: MotionDemo,
	},
];

export default function LibsPage() {
	// The page is lazy-loaded, so the browser's own hash scroll runs before
	// the sections exist. Scroll once they are mounted.
	onSettled(() => {
		const id = decodeURIComponent(location.hash.slice(1));
		if (!libs.some((lib) => lib.slug === id)) return;
		setTimeout(() =>
			document.getElementById(id)?.scrollIntoView({ behavior: "instant" }),
		);
	});

	return (
		<Page>
			<Section title="Libs">
				<p class="text-sm leading-relaxed text-muted-foreground">
					Live demos from <TextLink href={repo}>solidx</TextLink>, my SolidJS
					ports of React libraries. Work in progress. The UI on this site comes
					from its shadcn registry.
				</p>
			</Section>
			<For each={libs}>
				{(lib) => (
					<section id={lib.slug} class="flex scroll-mt-8 flex-col gap-3">
						<div>
							<h3 class="font-bold">
								<TextLink
									variant="quiet"
									href={`${repo}/tree/main/packages/kit/src/components/${lib.slug}`}
								>
									{lib.title}
								</TextLink>
							</h3>
							<p class="text-sm text-muted-foreground">{lib.description}</p>
						</div>
						<lib.Demo />
					</section>
				)}
			</For>
		</Page>
	);
}
