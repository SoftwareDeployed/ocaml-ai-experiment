/**
 * ocai for pi: three things the harness can do better than a shell command.
 *
 *   put      a tool that takes every change of a step as one text. `ocai put`
 *            works out what each file is to hold, and changes none unless every
 *            section applies. Then each is changed by a call of pi's own `write`
 *            or `edit`. So an editor that shows changes for review shows these
 *            too, and other extensions see them. From there on each file is on
 *            its own, as with calls that the model makes itself: one can fail,
 *            or be turned down in review, and the others stay.
 *   check    after the `write` and `edit` calls of a message, also those that
 *            `put` makes, format the OCaml and Reason files they changed,
 *            type-check them wherever they are compiled, and add the errors to
 *            the message's last result, so that no call is needed to see them.
 *            What did not compile before is looked up ahead of the first change,
 *            and left out. A file with a layout of its own keeps it. The model is
 *            told of all this in its instructions, by this extension and not by
 *            AGENTS.md, which other harnesses read too.
 *   protect  refuse a `write` or an `edit` that would change a file listed in
 *            `.ocai-protected`, under whatever name: links are followed. The
 *            shell can still change it.
 *
 * This is a pi package. In a project,
 *
 *   pi install -l git:github.com/SoftwareDeployed/ocaml-ai-experiment@COMMIT
 *
 * adds it to `.pi/settings.json`, which can also say which of check.ts, put.ts
 * and protect.ts to load. OCAI_PI narrows that for one session, as in
 * OCAI_PI=check, and OCAI_PI= leaves everything out. To try it without
 * installing: `pi -e pi-extension/ocai.ts`.
 *
 * What does the work is written in OCaml. Dune builds it in the package the
 * first time, so pi has to be started where `dune` is on the PATH. The check is
 * stopped after 120 seconds, or as many as OCAI_PI_SECONDS says. OCAI_PROGRAM
 * names an `ocai` to run in place of the one built here, as the tests do.
 */

import { spawn } from "node:child_process";
import { existsSync, readFileSync, realpathSync } from "node:fs";
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import { homedir, tmpdir } from "node:os";
import { basename, dirname, isAbsolute, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import type { ExtensionAPI, ExtensionContext, ExtensionToolContext } from "@earendil-works/pi-coding-agent";
import { DEFAULT_MAX_BYTES, DEFAULT_MAX_LINES, formatSize, truncateHead } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

/** Nobody asked for the check, so it must not hold a session up for long. */
const CHECK_SECONDS = Number(process.env.OCAI_PI_SECONDS) > 0 ? Number(process.env.OCAI_PI_SECONDS) : 120;
/** Nor may the look ahead of a change: this long for all the files of a message. */
const LOOK_SECONDS = Math.min(30, CHECK_SECONDS);

const NOT_KNOWN = "whether they compile is not known.";
const STILL_RUNS = ", and something it started may still run";

const PROTECTED = ".ocai-protected";
const DUNE_FILES = ["dune", "dune-project", "dune-workspace"];

/** A program with the arguments that come before those of a call. */
type Program = { file: string; args: string[] };

/** Where this package is, and what Dune builds there: apart from the `_build` of somebody who works on it. */
const PACKAGE = dirname(dirname(fileURLToPath(import.meta.url)));
const BUILT = join(PACKAGE, "_build_pi");

/** The programs of this package: what Dune builds, its arguments, and those that do the same for an `ocai`. */
const CHECK = { target: "pi-extension/main.exe", args: [] as string[], ocai: ["put", "--after"] };
const PLAN = { target: "bin/ocai.exe", args: ["put", "--plan"], ocai: ["put", "--plan"] };

/** `put` tells the check which files it is about to change, and waits until it has looked at them. */
const CHANGING = "ocai:changing";
type Changing = { ctx: ExtensionContext; paths: string[]; wait: (work: Promise<unknown>) => void };

const messageOf = (error: unknown) => (error instanceof Error ? error.message : String(error));

/** What the model is told of the check, for the formatters that work here. */
function aboutCheck(formatters: string[], put: boolean): string {
	const rules = [
		"After the `write` and `edit` calls of a message" + (put ? ", also those that `put` makes," : "") + " an extension looks at the OCaml, Reason and Dune files they changed. The message's last result then says what came of it, after the words `After the changes of this message:`. Without these words nothing was looked at.",
		"- It type-checks those files wherever they are compiled, also where a build copies them, and shows the errors in them, and those in other files there that Dune did not report before your changes. Do not run `dune build` for that. It does not link, bundle or test, nor look at what uses them in other directories: do that yourself, once, when the work is done.",
	];
	const languages = [formatters.includes("ocamlformat") ? "an OCaml" : "", formatters.includes("refmt") ? "a Reason" : ""].filter((name) => name !== "");
	if (languages.length > 0) {
		rules.push(
			`- It formats ${languages.join(" or ")} file that is new, or has been in the formatter's layout. Do not run a formatter. Write such a file with as few line breaks and as little indentation as the syntax allows.${formatters.includes("refmt") ? " In Reason keep the space in `{ |`, since `{|` begins a string." : ""}`,
			"- A file with a layout of its own is left in it, and the result names it. There, write your change in the layout around it.",
		);
	}
	return rules.join("\n");
}

type Replacement = { oldText?: unknown; newText?: unknown };

/** The replacements of an `edit` call. */
function replacements(input: unknown): Replacement[] {
	const { edits } = input as { edits?: unknown };
	return Array.isArray(edits) ? edits : [input as Replacement];
}

/**
 * What a call leaves in a file that held `text`, or nothing where that cannot
 * be told: pi's `edit` also finds a text that is only nearly the one given.
 */
function leaves(text: string | undefined, input: unknown): string | undefined {
	const { content } = input as { content?: unknown };
	if (typeof content === "string") return content;
	if (text === undefined || text.includes("\r")) return undefined;
	const found: { at: number; until: number; newText: string }[] = [];
	for (const { oldText, newText } of replacements(input)) {
		if (typeof oldText !== "string" || typeof newText !== "string" || oldText === "" || newText.includes("\r")) return undefined;
		const at = text.indexOf(oldText);
		if (at < 0 || text.indexOf(oldText, at + 1) >= 0) return undefined;
		found.push({ at, until: at + oldText.length, newText });
	}
	found.sort((one, other) => other.at - one.at);
	return found.reduce((now, { at, until, newText }) => now.slice(0, at) + newText + now.slice(until), text);
}

/**
 * Whether a file holds what a call said that it wrote, be it among other
 * changes. It can still be up for review in an editor, which can also save a
 * text of its own.
 */
function holdsChange(text: string, input: unknown): boolean {
	const plain = (part: string) => part.replaceAll("\r\n", "\n");
	const now = plain(text);
	const { content } = input as { content?: unknown };
	if (typeof content === "string") return now.trimEnd() === plain(content).trimEnd();
	return replacements(input).every(({ oldText, newText }) => {
		if (typeof oldText !== "string" || typeof newText !== "string") return false;
		return newText === "" ? !now.includes(plain(oldText)) : now.includes(plain(newText));
	});
}

/** What ended a run before it had ended by itself. */
type Stop = "aborted" | "time";
/** `left`: something that a stopped run had started may still run. */
type Run = { code: number; output: string; stopped?: Stop; left?: boolean };

/** A stopped run has this long to end by itself, then it is killed. */
const GRACE_MS = 2000;
/** And this long to be gone after that. Then it is let go, whatever is left. */
const GONE_MS = 1000;

/** One run of a program in the project, without a shell: how to stop it, and its end. */
function start(
	cwd: string,
	file: string,
	args: string[],
	input: string,
	signal: AbortSignal | undefined,
	seconds: number | undefined,
): { stop: (why: Stop) => void; end: Promise<Run> } {
	// The formatter and the build are its children. They are in one process group
	// with it, so that a signal reaches them too.
	const child = spawn(file, args, { cwd, detached: true, stdio: ["pipe", "pipe", "pipe"] });
	let group = child.pid;
	let out = "";
	let err = "";
	let code: number | undefined;
	let stopped: Stop | undefined;
	let settled = false;
	let limit: NodeJS.Timeout | undefined;
	let watch: NodeJS.Timeout | undefined;
	let done: (run: Run) => void;
	let failed: (error: Error) => void;
	const end = new Promise<Run>((resolved, rejected) => {
		done = resolved;
		failed = rejected;
	});

	/** Signal the group. False once nothing of it is left: its number may then be another's. */
	const tell = (name: NodeJS.Signals | 0): boolean => {
		if (group === undefined) return false;
		try {
			process.kill(-group, name);
			return true;
		} catch (error) {
			if ((error as NodeJS.ErrnoException).code !== "ESRCH") return true;
			group = undefined;
			return false;
		}
	};
	const settle = (how: { left?: boolean; error?: Error }) => {
		if (settled) return;
		settled = true;
		clearTimeout(limit);
		clearInterval(watch);
		signal?.removeEventListener("abort", abort);
		// Nothing here keeps pi waiting for a process that was let go.
		for (const pipe of [child.stdin, child.stdout, child.stderr]) pipe.destroy();
		child.unref();
		if (how.error !== undefined) failed(how.error);
		else done({ code: code ?? 1, output: out + err, stopped, left: how.left });
	};
	const stop = (why: Stop) => {
		if (stopped !== undefined || settled) return;
		stopped = why;
		const since = Date.now();
		let gone: number | undefined;
		let killed = false;
		tell("SIGTERM");
		// The end is looked for, and not waited for: a process that left the group
		// can hold the pipes open, and one that nobody reaps is never gone.
		watch = setInterval(() => {
			const now = Date.now();
			if (!tell(0)) {
				// What was said last may still be on its way. If the pipes stay open
				// after that, something that left the group holds them.
				gone ??= now;
				if (code !== undefined) settle({});
				else if (now - gone >= 200) settle({ left: true });
			} else if (now - since >= GRACE_MS + GONE_MS) settle({ left: true });
			else if (now - since >= GRACE_MS && !killed) killed = tell("SIGKILL");
		}, 20);
	};
	const abort = () => stop("aborted");

	child.stdout.on("data", (chunk) => (out += chunk));
	child.stderr.on("data", (chunk) => (err += chunk));
	child.on("error", (error) => settle({ error }));
	// What was written comes before what went wrong, as on a terminal.
	child.on("close", (ended) => {
		code = ended ?? 1;
		if (stopped === undefined) settle({});
	});
	child.stdin.on("error", () => {});
	child.stdin.end(input);
	if (seconds !== undefined) limit = setTimeout(() => stop("time"), seconds * 1000);
	signal?.addEventListener("abort", abort, { once: true });
	return { stop, end };
}

/**
 * The runs of a session, one at a time in a project: a script of another tool
 * may call `put` several times at once, Dune holds a lock on its build
 * directory, and a file is not to change under a formatter.
 */
function runs() {
	const turns = new Map<string, Promise<unknown>>();
	const stops = new Set<(why: Stop) => void>();
	let closing = false;
	const turn = async (...run: Parameters<typeof start>): Promise<Run> => {
		// Nothing is started for work that ended while it waited for its turn.
		if (closing || run[4]?.aborted) return { code: 1, output: "", stopped: "aborted" };
		const { stop, end } = start(...run);
		stops.add(stop);
		try {
			return await end;
		} finally {
			stops.delete(stop);
		}
	};
	return {
		run(cwd: string, { file, args }: Program, input = "", signal?: AbortSignal, seconds?: number): Promise<Run> {
			const next = () => turn(cwd, file, args, input, signal, seconds);
			const mine = (turns.get(cwd) ?? Promise.resolve()).then(next, next);
			turns.set(
				cwd,
				mine.catch(() => undefined),
			);
			return mine;
		},
		open() {
			closing = false;
		},
		/** End what runs, start nothing more, and wait until that is done. */
		async close() {
			closing = true;
			for (const stop of [...stops]) stop("aborted");
			await Promise.all(turns.values());
		},
	};
}

/** Where a path leads, links followed as far as it exists: a file that is yet to be written has a place too. */
function real(path: string): string {
	const rest: string[] = [];
	let current = path;
	for (;;) {
		try {
			return join(realpathSync(current), ...rest);
		} catch {
			const parent = dirname(current);
			if (parent === current) return path;
			rest.unshift(basename(current));
			current = parent;
		}
	}
}

/**
 * A path as the project names it, or nothing when it leads out of the project.
 * It is read as pi's own tools read it: `~` is the home directory and a
 * file:// address is a path. Links are followed, so that another name for a
 * file is that file.
 */
function inProject(cwd: string, raw: unknown): string | undefined {
	if (typeof raw !== "string" || raw.trim() === "") return undefined;
	let given = raw.trim();
	if (given === "~") given = homedir();
	else if (given.startsWith("~/")) given = join(homedir(), given.slice(2));
	if (/^file:\/\//.test(given)) {
		try {
			given = fileURLToPath(given);
		} catch {
			return undefined;
		}
	}
	const path = relative(real(cwd), real(resolve(cwd, given)));
	return path === "" || path === ".." || path.startsWith("../") || isAbsolute(path) ? undefined : path;
}

/** The files the project lists as given: one path on a line, `#` for a comment. */
function protectedPaths(cwd: string): Set<string> {
	const file = join(cwd, PROTECTED);
	if (!existsSync(file)) return new Set();
	const paths = readFileSync(file, "utf8")
		.split("\n")
		.map((line) => line.trim())
		.filter((line) => line !== "" && !line.startsWith("#"))
		.map((line) => inProject(cwd, line))
		.filter((path): path is string => path !== undefined);
	return new Set(paths);
}

/** What a file of the project holds on disk, or nothing if there is none to read. */
function onDisk(cwd: string, path: string): string | undefined {
	try {
		return readFileSync(join(cwd, path), "utf8");
	} catch {
		return undefined;
	}
}

/** A path of the project as pi's tools are to be given it. They read `~` as the home directory. */
const given = (path: string) => (/^[\w.]/.test(path) ? path : `./${path}`);

/** The file of the project that a call writes, if it writes one. */
function written(cwd: string, call: { toolName: string; input: unknown }): string | undefined {
	return call.toolName === "write" || call.toolName === "edit" ? inProject(cwd, (call.input as { path?: unknown }).path) : undefined;
}

/**
 * The call that gives a file its new text, or nothing if it has it. `write`
 * makes one that is new or blank. Any other is changed by an `edit` of the lines
 * that differ. That fails if somebody else has changed them, and it goes by the
 * text that an editor has under review, where there is one.
 */
function callFor(path: string, before: string | undefined, after: string): { name: "write" | "edit"; input: Record<string, unknown> } | undefined {
	if (before === undefined || before.trim() === "") return before === after ? undefined : { name: "write", input: { path: given(path), content: after } };
	// `edit` keeps the line endings of a file, and the mark some begin with.
	const lines = (text: string) => text.replace(/^\uFEFF/, "").replaceAll("\r\n", "\n").split("\n");
	const old = lines(before);
	const now = lines(after);
	if (old.join("\n") === now.join("\n")) return undefined;
	let top = 0;
	while (top < old.length && top < now.length && old[top] === now[top]) top++;
	let bottom = 0;
	while (bottom < old.length - top && bottom < now.length - top && old[old.length - 1 - bottom] === now[now.length - 1 - bottom]) bottom++;
	// The text to find has to be in the file once, and pi compares loosely: not
	// by the kind of quotes and dashes or the spaces that end a line. If its
	// letters and digits alone are there once, so is the text. And a line has to
	// be left in the place of others: no line is not the same as an empty one.
	const letters = (text: string) => text.normalize("NFKC").replace(/\W/g, "");
	const all = letters(old.join("\n"));
	for (let more = 1; ; more *= 2) {
		const oldText = old.slice(top, old.length - bottom).join("\n");
		const own = letters(oldText);
		if ((top === 0 && bottom === 0) || (now.length - bottom > top && own !== "" && all.indexOf(own) === all.lastIndexOf(own))) {
			return { name: "edit", input: { path: given(path), edits: [{ oldText, newText: now.slice(top, now.length - bottom).join("\n") }] } };
		}
		top = Math.max(0, top - more);
		bottom = Math.max(0, bottom - more);
	}
}

const textOf = (result: { content?: { type: string; text?: string }[] }) => (result.content ?? []).map((part) => part.text ?? "").join("\n");

/**
 * The text of a file that an editor has under review, or nothing if there is
 * none. pi-ide has a tool that reads it, some pages at a time. If there is one
 * that cannot be read whole, a change would lose the rest of it.
 */
async function draftOf(ctx: ExtensionToolContext, path: string, signal?: AbortSignal): Promise<string | undefined> {
	const unread = (why: string) => new Error(`${path} waits for review, and put cannot read the text there: ${why} Nothing was changed.`);
	if (!ctx.tools.some((tool) => tool.name === "read_ide_draft")) {
		if (onDisk(ctx.cwd, path) === undefined) throw unread("this session has no tool for it.");
		return undefined;
	}
	const pages: string[] = [];
	for (let offset = 1; ; ) {
		const { result, isError } = await ctx.executeTool("read_ide_draft", { path: given(path), offset }, { signal });
		if (isError) {
			const why = textOf(result);
			// Accepted or turned down by now, or it never was under review.
			if (pages.length === 0 && /\bno\b[^.]*\bdraft\b/i.test(why)) return undefined;
			throw unread(why);
		}
		const page = (result.details as { truncation?: { content: string; outputLines: number } } | undefined)?.truncation;
		if (page === undefined) return [...pages, textOf(result)].join("\n");
		if (page.outputLines === 0) throw unread(`line ${offset} is too long.`);
		pages.push(page.content);
		offset += page.outputLines;
	}
}

/** Keep the beginning, where the first error is, and say where the rest went. */
async function cut(output: string): Promise<string> {
	const truncation = truncateHead(output, { maxLines: DEFAULT_MAX_LINES, maxBytes: DEFAULT_MAX_BYTES });
	if (!truncation.truncated) return truncation.content;
	const file = join(await mkdtemp(join(tmpdir(), "ocai-put-")), "output.txt");
	await writeFile(file, output, "utf8");
	return (
		`${truncation.content}\n\n[Output cut: ${truncation.outputLines} of ${truncation.totalLines} lines ` +
		`(${formatSize(truncation.outputBytes)} of ${formatSize(truncation.totalBytes)}). All of it is in ${file}]`
	);
}

/** The extension with the features named here, or with those of them that OCAI_PI names too. */
export function ocai(selected = "put,check,protect") {
	const names = (list: string) => list.split(",").map((name) => name.trim());
	const wanted = names(process.env.OCAI_PI ?? selected);
	return (pi: ExtensionAPI) => extension(pi, new Set(names(selected).filter((name) => wanted.includes(name))));
}

export default ocai();

function extension(pi: ExtensionAPI, features: Set<string>) {
	const { run, open, close } = runs();
	pi.on("session_start", async () => open());
	// A session that ends takes with it what it started.
	pi.on("session_shutdown", close);

	/** A program of this package, built if it has not been, with the OCaml on the PATH. */
	const program = async ({ target, args, ocai }: typeof CHECK): Promise<Program> => {
		if (process.env.OCAI_PROGRAM) return { file: process.env.OCAI_PROGRAM, args: ocai };
		const build = () =>
			run(PACKAGE, { file: "dune", args: ["build", "--root", ".", "--build-dir", BUILT, `./${target}`] }, "", undefined, CHECK_SECONDS).catch((error) => {
				throw (error as NodeJS.ErrnoException).code === "ENOENT" ? new Error("dune is not on the PATH") : error;
			});
		let built = await build();
		// Sessions that start at the same time build at the same time, and Dune
		// turns away all but the first.
		for (let tries = 0; tries < 40 && built.code !== 0 && /watch-mode server|locked the build/.test(built.output.replace(/\s+/g, " ")); tries++) {
			await new Promise((resolved) => setTimeout(resolved, 250));
			built = await build();
		}
		if (built.code !== 0) {
			const why = built.output.split("\n").find((line) => line.startsWith("Error"));
			throw new Error(`dune could not build ${target} in ${PACKAGE}${why === undefined ? "" : `. ${why}`}`);
		}
		return { file: join(BUILT, "default", target), args };
	};

	if (features.has("put")) {
		// Files whose last `write` or `edit` worked and changed nothing on disk. An
		// editor that shows changes for review has their text.
		const proposed = new Set<string>();
		const held = new Map<string, string | undefined>();
		pi.on("tool_call", async (event, ctx) => {
			const path = written(ctx.cwd, event);
			if (path !== undefined) held.set(event.toolCallId, onDisk(ctx.cwd, path));
			return undefined;
		});
		pi.on("tool_result", async (event, ctx) => {
			const path = written(ctx.cwd, event);
			if (path !== undefined && !event.isError) {
				if (held.get(event.toolCallId) === onDisk(ctx.cwd, path)) proposed.add(path);
				else proposed.delete(path);
			}
			held.delete(event.toolCallId);
			return undefined;
		});

		pi.registerTool({
			name: "put",
			label: "put",
			description: [
				"Make every change of a step to the project's files in one call. Nothing is changed unless every section applies. Each file is then changed by a call of `write` or `edit`, so one can fail, or wait for review, on its own: the result says which.",
				"`changes` is one text: lines NAME=DIRECTORY first, used as $NAME in paths, then one section for each change:",
				"== $NAME/file            the whole text of a file",
				"== $NAME/file @ name     the new text of the definition of name; in a dune file, of the stanza with that name",
				"== $NAME/file +          text to add at the end",
				"== $NAME/file ~          text to find, then a line ==>, then its replacement",
				'A line of a text cannot begin with "== ".',
			].join("\n"),
			promptSnippet: "Make all the changes of a step to files in one call",
			parameters: Type.Object({
				changes: Type.String({
					description: "Lines NAME=DIRECTORY, then sections that begin with a line == PATH, == PATH @ NAME, == PATH + or == PATH ~",
				}),
			}),
			// It changes files: not beside another call of the same message.
			executionMode: "sequential",
			async execute(_toolCallId, params, signal, _onUpdate, ctx) {
				const missing = ["write", "edit"].find((name) => !ctx.tools.some((tool) => tool.name === name));
				if (missing !== undefined) throw new Error(`put changes files by calls of write and edit, and this session has no ${missing}.`);
				const directories: string[] = [];
				try {
					const { file, args } = await program(PLAN).catch((error) => {
						throw new Error(`put cannot run: ${messageOf(error)}. Nothing was changed.`);
					});
					/** What each file is to hold, by a run that has a directory of its own. */
					const plan = async (drafts: Map<string, string>) => {
						const directory = await mkdtemp(join(tmpdir(), "ocai-plan-"));
						directories.push(directory);
						for (const [path, text] of drafts) {
							await mkdir(dirname(join(directory, "drafts", path)), { recursive: true });
							await writeFile(join(directory, "drafts", path), text, "utf8");
						}
						const planned = await run(ctx.cwd, { file, args: [...args, directory] }, params.changes, signal, CHECK_SECONDS).catch((error) => {
							throw new Error(`put cannot run: ${messageOf(error)}. Nothing was changed.`);
						});
						if (planned.stopped !== undefined) throw new Error("put was stopped. Nothing was changed.");
						return { ...planned, directory };
					};
					let planned = await plan(new Map());
					const paths = (onDisk(planned.directory, "paths") ?? "").split("\n").filter((path) => path !== "");
					const listed = protectedPaths(ctx.cwd);
					const refused = [...new Set(paths.map((path) => inProject(ctx.cwd, given(path)) ?? path))].filter((path) => listed.has(path));
					if (refused.length > 0) throw new Error(`Nothing was changed: ${refused.join(", ")} is listed in ${PROTECTED} and is not to be changed.`);
					// A change goes on from the text under review, if there is one.
					const drafts = new Map<string, string>();
					for (const path of paths.filter((path) => proposed.has(inProject(ctx.cwd, given(path)) ?? path))) {
						const text = await draftOf(ctx, path, signal);
						if (text !== undefined) drafts.set(path, text);
					}
					if (drafts.size > 0) planned = await plan(drafts);
					if (planned.code !== 0) throw new Error(await cut(planned.output.trim() === "" ? `ocai put ended with ${planned.code} and said nothing.` : planned.output.trimEnd()));

					const looks: Promise<unknown>[] = [];
					pi.events.emit(CHANGING, { ctx, paths: paths.map(given), wait: (work) => looks.push(work) } satisfies Changing);
					await Promise.all(looks);
					const failed: { path: string; why: string }[] = [];
					const same: string[] = [];
					const waiting: string[] = [];
					let review = "";
					let terminate: boolean | undefined;
					const left = [...paths];
					while (left.length > 0 && !signal?.aborted && !terminate) {
						const path = left.shift() as string;
						const call = callFor(path, onDisk(planned.directory, join("before", path)), onDisk(planned.directory, join("after", path)) ?? "");
						if (call === undefined) {
							same.push(path);
							continue;
						}
						const was = onDisk(ctx.cwd, path);
						const { result, isError } = await ctx.executeTool(call.name, call.input, { signal });
						if (isError) failed.push({ path, why: textOf(result) });
						else if (onDisk(ctx.cwd, path) === was) {
							waiting.push(path);
							review ||= textOf(result);
						}
						terminate = result.terminate;
					}
					const not = [...failed.map(({ path }) => path), ...same, ...left];
					const lines = planned.output.trimEnd().split("\n").filter((line) => !not.some((path) => line.startsWith(`${path}: `)));
					if (same.length > 0) lines.push(`already so: ${same.join(", ")}`);
					if (waiting.length > 0) lines.push(`not on disk yet: ${waiting.join(", ")}`, review);
					for (const { path, why } of failed) lines.push(`${path}: not changed. ${why}`);
					if (left.length > 0) lines.push(`put was stopped, and did not come to: ${left.join(", ")}`);
					const text = await cut(lines.filter((line) => line !== "").join("\n"));
					return { content: [{ type: "text", text }], details: { waiting, failed, left }, isError: failed.length + left.length > 0, terminate };
				} finally {
					for (const directory of directories) await rm(directory, { recursive: true, force: true });
				}
			},
		});
	}

	if (features.has("check")) {
		// The calls of one message are one step: a library and the module it
		// names, an interface and its implementation. A build between two of them
		// reports as an error what is only not written yet. So the check runs once,
		// at the result of the message's last call. By then every call has ended:
		// pi hands on the results in the order of the calls, after all of them, or
		// one by one where the calls themselves run one by one.
		let lastCall: string | undefined;
		// The files that the calls of a message write: what each held before the
		// message, what the calls that worked leave in it, if that can be told, and
		// the last of them.
		const changes = new Map<string, { before?: string; after?: string; call?: unknown }>();
		/** The source or Dune file that a call writes, if it writes one. */
		const source = (cwd: string, call: { toolName: string; input: unknown }): string | undefined => {
			const path = written(cwd, call);
			return path !== undefined && (/\.(ml|mli|re|rei)$/.test(path) || DUNE_FILES.includes(basename(path))) ? path : undefined;
		};

		// What does the work. Without it nothing is looked at, and the model is not
		// told that it is. Whoever started pi is, once.
		let checker: Program | undefined;
		let formatters: string[] = [];
		// What did not compile before the session changed it is kept in a directory,
		// so that a check tells what is new. Each file is looked at once.
		let state: string | undefined;
		const looked = new Set<string>();
		let lookSeconds = 0;
		/** Say in the footer what a session waits for. */
		const showing = async <T>(ctx: ExtensionContext, what: string, work: Promise<T>): Promise<T> => {
			if (ctx.hasUI) ctx.ui.setStatus("ocai", what);
			try {
				return await work;
			} finally {
				if (ctx.hasUI) ctx.ui.setStatus("ocai", undefined);
			}
		};
		const look = async (ctx: ExtensionContext, sources: (string | undefined)[]) => {
			const paths = [...new Set(sources)].filter((path): path is string => path !== undefined && !looked.has(path));
			if (checker === undefined || paths.length === 0) return;
			for (const path of paths) looked.add(path);
			const since = Date.now();
			try {
				state ??= await mkdtemp(join(tmpdir(), "ocai-state-"));
				// A second is always left: enough to note that these were not looked at.
				const ahead = run(ctx.cwd, { file: checker.file, args: [...checker.args, "--look", state, ...paths] }, "", ctx.signal, Math.max(1, lookSeconds));
				await showing(ctx, "looking at what compiles before the change", ahead);
			} catch {
				// Then the check does not know what is new, and says so.
			}
			lookSeconds -= (Date.now() - since) / 1000;
		};
		pi.on("session_start", async (_event, ctx) => {
			const off = (why: string) => {
				checker = undefined;
				if (ctx.hasUI) ctx.ui.notify(`Changes are not formatted and type-checked: ${why}.`, "warning");
			};
			try {
				checker = await program(CHECK);
				const dune = await run(ctx.cwd, { file: "dune", args: ["--version"] }, "", undefined, CHECK_SECONDS);
				if (dune.code !== 0) return off("dune does not run here");
				const known = await run(ctx.cwd, { file: checker.file, args: [...checker.args, "--formatters"] }, "", undefined, CHECK_SECONDS);
				formatters = known.code === 0 ? known.output.split("\n") : [];
			} catch (error) {
				off(messageOf(error));
			}
		});
		pi.on("before_agent_start", async (event) => {
			if (checker !== undefined) event.systemPromptOptions.sections.after_changes = aboutCheck(formatters, pi.getActiveTools().includes("put"));
		});

		// All that `put` changes is looked at before the first of its calls.
		const quiet = pi.events.on(CHANGING, (changing) => {
			const { ctx, paths, wait } = changing as Changing;
			wait(look(ctx, paths.map((path) => source(ctx.cwd, { toolName: "write", input: { path } }))));
		});
		pi.on("session_shutdown", async () => quiet());

		pi.on("tool_call", async (event, ctx) => {
			const path = source(ctx.cwd, event);
			if (path === undefined) return undefined;
			if (!changes.has(path)) {
				const before = onDisk(ctx.cwd, path);
				changes.set(path, { before, after: before });
			}
			// A call that a script of another tool makes is not in the message.
			await look(ctx, [path]);
			return undefined;
		});
		pi.on("session_shutdown", async () => {
			if (state !== undefined) await rm(state, { recursive: true, force: true });
			state = undefined;
			looked.clear();
		});
		pi.on("tool_result", async (event, ctx) => {
			const change = event.isError ? undefined : changes.get(source(ctx.cwd, event) ?? "");
			if (change !== undefined) {
				change.after = leaves(change.after, event.input);
				change.call = event.input;
			}
			return undefined;
		});

		pi.on("message_end", async (event, ctx) => {
			const message = event.message;
			if (message.role === "assistant") {
				const calls = message.content.filter((part) => part.type === "toolCall");
				lastCall = calls.at(-1)?.id;
				changes.clear();
				lookSeconds = LOOK_SECONDS;
				// All at once, before the first of them runs. Those of a message that was
				// cut off, stopped or that failed do not run.
				if (["length", "aborted", "error"].includes(message.stopReason)) return undefined;
				await look(ctx, calls.map((call) => source(ctx.cwd, { toolName: call.name, input: call.arguments })));
				return undefined;
			}
			if (message.role !== "toolResult" || message.toolCallId !== lastCall) return undefined;
			// Only what is on disk is looked at: a change can be up for review, and a
			// later call of the same message may have moved or removed a file.
			const paths: string[] = [];
			const texts = new Map<string, string>();
			for (const [path, { before, after, call }] of changes) {
				const now = onDisk(ctx.cwd, path);
				if (call === undefined || now === undefined || now === before) continue;
				if (now !== after && !holdsChange(now, call)) continue;
				paths.push(path);
				if (before !== undefined) texts.set(join("before", path), before);
				// Without this it is type-checked, and not formatted: somebody else may
				// have written it as well.
				if (now === after) texts.set(join("after", path), after);
			}
			changes.clear();
			if (paths.length === 0 || checker === undefined) return undefined;
			let said: string;
			const directory = await mkdtemp(join(tmpdir(), "ocai-texts-"));
			try {
				for (const [path, text] of texts) {
					await mkdir(dirname(join(directory, path)), { recursive: true });
					await writeFile(join(directory, path), text, "utf8");
				}
				const check = { file: checker.file, args: [...checker.args, "--texts", directory, ...(state === undefined ? [] : ["--state", state]), ...paths.sort()] };
				const { code, output, stopped, left } = await showing(ctx, "type-checking the change", run(ctx.cwd, check, "", ctx.signal, CHECK_SECONDS));
				if (stopped !== undefined) {
					const when = stopped === "time" ? `after ${CHECK_SECONDS} s` : "with the work it was for";
					said = `The check was stopped ${when}${left ? STILL_RUNS : ""}: ${NOT_KNOWN}\n${output}`;
				} else if (output.trim() !== "") said = output;
				else if (code !== 0) said = `The check ended with ${code} and said nothing: ${NOT_KNOWN}`;
				else return undefined;
			} catch (error) {
				said = `The check did not run, ${error instanceof Error ? error.message : error}: ${NOT_KNOWN}`;
			} finally {
				await rm(directory, { recursive: true, force: true });
			}
			// The calls themselves worked: their results stay, and what the formatter
			// and the build said comes after the last, which may be of another tool.
			const text = `After the changes of this message:\n${await cut(said.trimEnd())}`;
			return { message: { ...message, content: [...message.content, { type: "text" as const, text }] } };
		});
	}

	if (features.has("protect")) {
		// Only the tools that write are stopped here. A shell command can still change a listed file.
		pi.on("tool_call", async (event, ctx) => {
			const path = written(ctx.cwd, event);
			if (path === undefined || !protectedPaths(ctx.cwd).has(path)) return undefined;
			return { block: true, reason: `${path} is listed in ${PROTECTED} and is not to be changed.` };
		});
	}
}
