import { Button as ButtonPrimitive } from "@ui-sdk/solid/button";
import type { ComponentProps } from "solid-js";
import { omit } from "solid-js";
import { type ClassValue, cn, partClass } from "@/lib/utils";

const buttonBase =
	"group/button inline-flex shrink-0 items-center justify-center rounded-md border border-transparent bg-clip-padding text-xs/relaxed font-medium whitespace-nowrap transition-all outline-none select-none focus-visible:border-ring focus-visible:ring-2 focus-visible:ring-ring/30 disabled:pointer-events-none disabled:opacity-50 data-disabled:pointer-events-none data-disabled:opacity-50 data-pending:cursor-progress aria-invalid:border-destructive aria-invalid:ring-2 aria-invalid:ring-destructive/20 dark:aria-invalid:border-destructive/50 dark:aria-invalid:ring-destructive/40 [&_svg]:pointer-events-none [&_svg]:shrink-0 [&_svg:not([class*='size-'])]:size-4";

const buttonVariantClasses = {
	default: "bg-primary text-primary-foreground hover:bg-primary/80",
	outline:
		"border-border hover:bg-input/50 hover:text-foreground aria-expanded:bg-muted aria-expanded:text-foreground data-open:bg-muted data-open:text-foreground dark:bg-input/30",
	secondary:
		"bg-secondary text-secondary-foreground hover:bg-[color-mix(in_oklch,var(--secondary),var(--foreground)_5%)] aria-expanded:bg-secondary aria-expanded:text-secondary-foreground",
	ghost:
		"hover:bg-muted hover:text-foreground aria-expanded:bg-muted aria-expanded:text-foreground dark:hover:bg-muted/50",
	destructive:
		"bg-destructive/10 text-destructive hover:bg-destructive/20 focus-visible:border-destructive/40 focus-visible:ring-destructive/20 dark:bg-destructive/20 dark:hover:bg-destructive/30 dark:focus-visible:ring-destructive/40",
	link: "text-primary underline-offset-4 hover:underline",
};

const buttonSizeClasses = {
	default:
		"h-7 gap-1 px-2 text-xs/relaxed has-data-[icon=inline-end]:pr-1.5 has-data-[icon=inline-start]:pl-1.5 [&_svg:not([class*='size-'])]:size-3.5",
	xs: "h-5 gap-1 rounded-sm px-2 text-[0.625rem] has-data-[icon=inline-end]:pr-1.5 has-data-[icon=inline-start]:pl-1.5 [&_svg:not([class*='size-'])]:size-2.5",
	sm: "h-6 gap-1 px-2 text-xs/relaxed has-data-[icon=inline-end]:pr-1.5 has-data-[icon=inline-start]:pl-1.5 [&_svg:not([class*='size-'])]:size-3",
	lg: "h-8 gap-1 px-2.5 text-xs/relaxed has-data-[icon=inline-end]:pr-2 has-data-[icon=inline-start]:pl-2 [&_svg:not([class*='size-'])]:size-4",
	icon: "size-7 [&_svg:not([class*='size-'])]:size-3.5",
	"icon-xs": "size-5 rounded-sm [&_svg:not([class*='size-'])]:size-2.5",
	"icon-sm": "size-6 [&_svg:not([class*='size-'])]:size-3",
	"icon-lg": "size-8 [&_svg:not([class*='size-'])]:size-4",
};

export type ButtonVariant = keyof typeof buttonVariantClasses;
export type ButtonSize = keyof typeof buttonSizeClasses;

export function buttonVariants(options?: {
	variant?: ButtonVariant;
	size?: ButtonSize;
	class?: ClassValue;
}) {
	return cn(
		buttonBase,
		buttonVariantClasses[options?.variant ?? "default"],
		buttonSizeClasses[options?.size ?? "default"],
		options?.class,
	);
}

export type ButtonProps = ComponentProps<typeof ButtonPrimitive> & {
	variant?: ButtonVariant;
	size?: ButtonSize;
};

/** A button on ui-sdk's Button: native props, `render` for links, and a pending state for async `onClick`. */
export function Button(props: ButtonProps) {
	const rest = omit(props, "variant", "size");
	return (
		<ButtonPrimitive
			data-variant={props.variant ?? "default"}
			data-size={props.size ?? "default"}
			{...rest}
			class={partClass(
				() => buttonVariants({ variant: props.variant, size: props.size }),
				props.class,
			)}
		/>
	);
}
