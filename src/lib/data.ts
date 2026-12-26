export type Status = "live" | "wip" | "done";

export type Project = {
	title: string;
	description: string;
	tags: string[];
	status?: Status;
	link?: string;
	repo?: string;
	featured?: boolean;
};

export type Experience = {
	role: string;
	company: string;
	period: string;
	highlights: string[];
};

export type SkillGroup = {
	name: string;
	skills: string[];
};

export type Contact = { label: string; href: string };

const gh = (repo: string) => `https://github.com/bieniucieniu/${repo}`;

export const projects: Project[] = [
	{
		title: "solidx",
		description:
			"SolidJS ports of Tiptap, xyflow, Motion and Excalidraw (alpha), plus shadcn-style UI and Material 3 registries. This site uses its components.",
		tags: ["SolidJS", "TypeScript", "Tailwind CSS", "shadcn registry"],
		status: "wip",
		link: "https://solidx.kurwidolek.com/",
		repo: gh("solidx"),
		featured: true,
	},
	{
		title: "cookbook",
		description:
			"A test of what AI agents can build under my direction: a recipe app with a Kotlin API on Postgres, a Solid web app and a Compose Multiplatform mobile app.",
		tags: ["Kotlin", "Micronaut", "SolidJS", "Compose", "Postgres"],
		status: "wip",
		link: "https://cookbook.kurwidolek.com/",
		repo: gh("cookbook"),
		featured: true,
	},
	{
		title: "infra",
		description:
			"Flux GitOps repo for my Raspberry Pi k3s cluster. It runs cookbook, solidx, breakout and my CV generator.",
		tags: ["Kubernetes", "k3s", "FluxCD", "Traefik"],
		status: "live",
		repo: gh("infra"),
		featured: true,
	},
	{
		title: "zula",
		description:
			"A test of what AI agents can build under my direction: a starter kit for small-company apps, with sign-in, a company profile, and web and mobile shells on one API.",
		tags: ["Kotlin", "Ktor", "React", "Expo"],
		status: "wip",
		repo: gh("zula"),
	},
	{
		title: "Bracia Bień",
		description:
			"Website for my father's shop, with an admin page for managing the site's images. Images are uploaded with UploadThing, data is in Turso.",
		tags: ["Next.js", "Drizzle", "Turso", "shadcn/ui", "Framer Motion"],
		status: "live",
		link: "https://braciabien.pl/",
		repo: gh("bracia-bien"),
	},
	{
		title: "breakout",
		description:
			"Breakout game in React with react-three-fiber, p2 physics and zustand for state.",
		tags: ["React", "react-three-fiber", "p2", "vanilla-extract"],
		status: "done",
		link: "https://breakout.kurwidolek.com/",
		repo: gh("breakout"),
	},
	{
		title: "ball",
		description: "Ball and object physics simulation.",
		tags: ["Zig", "raylib"],
		status: "wip",
		repo: gh("ball"),
	},
];

export const experiences: Experience[] = [
	{
		role: "Software Developer",
		company: "Correct K. Błaszczyk i Wspólnicy",
		period: "04.2024 – present",
		highlights: [
			"Integration platform (in development): I own the project setup, connect its parts and actively develop it. Java Spring Boot API with Apache Camel and Kafka, React and TanStack web UI, Keycloak for auth.",
			"Supplier data tool (EUDR): joined in late 2025 and mainly cleaned up the frontend codebase, around TanStack Form, Query and Table.",
			"Internal apps over data warehouse structures: Kotlin and Spring Boot backend, React and shadcn/ui frontend.",
			"Data-collection mobile app: first in React Native, then rewritten in Jetpack Compose for low-spec field devices.",
			"Unit and end-to-end tests with Vitest, JUnit and Playwright, run in GitLab CI/CD.",
			"Built the GitOps workflow (GitLab CI/CD, Kubernetes, FluxCD) from scratch. I own CI/CD and run the clusters.",
		],
	},
	{
		role: "Frontend Developer (freelance)",
		company: "Self-employed",
		period: "2022 – 2024",
		highlights: ["Next.js and TypeScript websites for local businesses."],
	},
];

export const skills: SkillGroup[] = [
	{
		name: "Frontend",
		skills: [
			"TypeScript",
			"React",
			"Next.js",
			"SolidJS",
			"TanStack",
			"Tailwind CSS",
		],
	},
	{
		name: "Mobile",
		skills: ["React Native", "Jetpack Compose"],
	},
	{
		name: "Backend",
		skills: [
			"Java",
			"Kotlin",
			"Spring Boot",
			"Ktor",
			"Go",
			"Kafka",
			"Keycloak",
			"Postgres",
		],
	},
	{
		name: "Testing",
		skills: ["Vitest", "JUnit", "Playwright"],
	},
	{
		name: "Infra",
		skills: ["Docker", "Kubernetes", "FluxCD", "GitLab CI/CD", "Linux", "Nix"],
	},
];

export const contacts: Contact[] = [
	{ label: "GitHub", href: "https://github.com/bieniucieniu" },
	{
		label: "LinkedIn",
		href: "https://www.linkedin.com/in/mikołaj-bień-6090b2237",
	},
	{ label: "bienmikolaj@gmail.com", href: "mailto:bienmikolaj@gmail.com" },
];
