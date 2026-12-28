import { Bird, Egg } from "@lucide/solid";
import { Show } from "solid-js";
import { Button } from "@/components/ui/button";
import { Toggle } from "@/components/ui/toggle";
import { Chicks } from "@/lib/chicks";
import { invertControl } from "@/lib/utils";

/**
 * Top-right controls: an on/off toggle for the chicks (off removes them all,
 * on brings a fresh flock; remembered across visits) and, while they are on,
 * a button to respawn them.
 */
export function ChicksControls(props: { game: Chicks }) {
	return (
		<Show when={props.game.chicks}>
			{/* data-chicks-controls: presses here drop no seed (lib/chicks.ts). */}
			<div data-chicks-controls class="fixed top-3 right-3 z-10 flex gap-1">
				<Show when={props.game.on}>
					<Button
						variant="outline"
						size="icon"
						class={invertControl}
						aria-label="Respawn chicks"
						title="Respawn chicks"
						onClick={() => props.game.respawn()}
					>
						<Egg />
					</Button>
				</Show>
				<Toggle
					variant="outline"
					class={invertControl}
					aria-label="Chicks"
					title={props.game.on ? "Remove all chicks" : "Bring the chicks back"}
					pressed={props.game.on}
					onPressedChange={(it) => props.game.setOn(it)}
				>
					<Bird />
				</Toggle>
			</div>
		</Show>
	);
}
