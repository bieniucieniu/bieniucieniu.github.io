import type { JSX } from "@solidjs/web";
import { omit } from "solid-js";
import { cn } from "@/lib/utils";

/**
 * Black and white only, so state is shown with underlines, not colour:
 * - inline: links inside text, always underlined
 * - quiet: nav and list links, dotted underline on hover, solid on the current
 *   page (the router sets `aria-current` on links)
 */
const variants = {
	inline: "underline underline-offset-4 hover:decoration-2",
	quiet:
		"underline-offset-4 decoration-dotted hover:underline aria-[current=page]:underline aria-[current=page]:decoration-solid",
};

export type TextLinkProps = JSX.AnchorHTMLAttributes<HTMLAnchorElement> & {
	href: string;
	variant?: keyof typeof variants;
};

/**
 * Plain link: the router picks up internal paths by itself. http(s) links open
 * in a new tab.
 */
export function TextLink(props: TextLinkProps) {
	const rest = omit(props, "variant");
	const newTab = () => props.href.startsWith("http");

	return (
		<a
			target={newTab() ? "_blank" : undefined}
			rel={newTab() ? "noreferrer" : undefined}
			{...rest}
			class={cn(variants[props.variant ?? "inline"], props.class)}
		/>
	);
}
