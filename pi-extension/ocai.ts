/**
 * ocai for pi: three things the harness can do better than a shell command.
 *
 *   put      a tool that takes every change of a step as one text and gives it
 *            to `./ocai put`, which writes, formats and builds. As a tool it
 *            has no here-document to quote and no shell variable to set.
 *   check    after the `write` and `edit` calls of a message, format the
 *            OCaml and Reason files they changed, build their directories, and
 *            add the first error to the message's last result, so that no call
 *            is needed to see it. A file with a layout of its own keeps it.
 *            The model is told of all this in its instructions, by this
 *            extension and not by AGENTS.md, which other harnesses read too.
 *   protect  refuse a `write`, an `edit` or a `put` that would change a file
 *            listed in `.ocai-protected`, under whatever name: links are
 *            followed. The shell can still change it.
 *
 * OCAI_PI selects them, as in OCAI_PI=put or OCAI_PI=check,protect. Without it
 * all three are on. The check is stopped after 120 seconds, or as many as
 * OCAI_PI_SECONDS says. The project needs `./ocai`, which `ocai bootstrap`
 * puts there, and pi has to be started where `dune` is on the PATH.
 *
 * Load it with `pi -e pi-extension/ocai.ts`. For a project, copy it to
 * `.pi/extensions/ocai/` beside an `index.ts` that says which of the three the
 * project uses:
 *
 *   import { ocai } from "./ocai.ts";
 *   export default ocai("check");
 */

import { spawn } from "node:child_process";
import { accessSync, constants, existsSync, readFileSync, realpathSync } from "node:fs";
import { mkdtemp, writeFile } from "node:fs/promises";
import { homedir, tmpdir } from "node:os";
import { basename, delimiter, dirname, isAbsolute, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { DEFAULT_MAX_BYTES, DEFAULT_MAX_LINES, formatSize, truncateHead } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

/** Nobody asked for the check, so it must not hold a session up for long. */
const CHECK_SECONDS = Number(process.env.OCAI_PI_SECONDS) > 0 ? Number(process.env.OCAI_PI_SECONDS) : 120;

const NOT_KNOWN = "whether they build is not known.";
const STILL_RUNS = ", and something it started may still run";

const PROTECTED = ".ocai-protected";
const DUNE_FILES = ["dune", "dune-project", "dune-workspace"];

/** Whether a program can be run by its name. */
function onPath(name: string): boolean {
	return (process.env.PATH ?? "").split(delimiter).some((dir) => {
		try {
			accessSync(join(dir, name), constants.X_OK);
			return dir !== "";
		} catch {
			return false;
		}
	});
}

/** What the model is told of the check, for the formatters that are there. */
function aboutCheck(cwd: string): string {
	const reason = onPath("refmt");
	const ocaml = onPath("ocamlformat") && existsSync(join(cwd, ".ocamlformat"));
	const rules = [
		"After the `write` and `edit` calls of a message an extension looks at the OCaml, Reason and Dune files they changed. The message's last result says what came of it, after the words `After the changes of this message:`, with the first error.",
		"- It builds the directories of those files. Do not run `dune build` for that. It does not build what depends on them: check that yourself, once, when the work is done.",
	];
	if (reason || ocaml) {
		const languages = [ocaml ? "an OCaml" : "", reason ? "a Reason" : ""].filter((name) => name !== "").join(" or ");
		rules.push(
			`- It formats ${languages} file that is new, or was in the formatter's layout at the last commit. Do not run a formatter. Write such a file with as few line breaks and as little indentation as the syntax allows.${reason ? " In Reason keep the space in `{ |`, since `{|` begins a string." : ""}`,
			"- A file with a layout of its own is left in it, and the result names it. There, write your change in the layout around it.",
		);
	}
	return rules.join("\n");
}

/** What ended a run of `./ocai` before it had ended by itself. */
type Stop = "aborted" | "time";
/** `left`: something that a stopped run had started may still run. */
type Run = { code: number; output: string; stopped?: Stop; left?: boolean };

/** A stopped run has this long to end by itself, then it is killed. */
const GRACE_MS = 2000;
/** And this long to be gone after that. Then it is let go, whatever is left. */
const GONE_MS = 1000;

/** One run of `./ocai` in the project, without a shell: how to stop it, and its end. */
function start(
	cwd: string,
	args: string[],
	input: string,
	signal: AbortSignal | undefined,
	seconds: number | undefined,
): { stop: (why: Stop) => void; end: Promise<Run> } {
	// The formatter and the build are children of `./ocai`. They are in one
	// process group with it, so that a signal reaches them too.
	const child = spawn("./ocai", args, { cwd, detached: true, stdio: ["pipe", "pipe", "pipe"] });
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
		if (closing || run[3]?.aborted) return { code: 1, output: "", stopped: "aborted" };
		const { stop, end } = start(...run);
		stops.add(stop);
		try {
			return await end;
		} finally {
			stops.delete(stop);
		}
	};
	return {
		run(cwd: string, args: string[], input: string, signal?: AbortSignal, seconds?: number): Promise<Run> {
			const next = () => turn(cwd, args, input, signal, seconds);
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

/** The files a text of changes names: lines NAME=DIRECTORY, then sections that begin with `== PATH`. */
function pathsOfChanges(cwd: string, changes: string): string[] {
	const names = new Map<string, string>();
	const paths: string[] = [];
	let sections = false;
	for (const line of changes.split("\n")) {
		if (line.startsWith("== ")) {
			sections = true;
			const word = line.slice(3).trim().split(/\s+/)[0] ?? "";
			const expanded = word.replace(/\$\{?([A-Za-z0-9_]+)\}?/g, (_all, name) => names.get(name) ?? "");
			const path = inProject(cwd, expanded);
			if (path !== undefined) paths.push(path);
		} else if (!sections) {
			const named = /^\s*([A-Za-z0-9_]+)\s*=\s*(.*?)\s*$/.exec(line);
			if (named) names.set(named[1], named[2].replace(/^(['"])(.*)\1$/, "$2"));
		}
	}
	return paths;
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

/** The extension with the features that OCAI_PI selects, or else those named here. */
export function ocai(selected = "put,check,protect") {
	return (pi: ExtensionAPI) => extension(pi, new Set((process.env.OCAI_PI ?? selected).split(",").map((name) => name.trim())));
}

export default ocai();

function extension(pi: ExtensionAPI, features: Set<string>) {
	const { run, open, close } = runs();
	pi.on("session_start", async () => open());
	// A session that ends takes with it what it started.
	pi.on("session_shutdown", close);

	if (features.has("put")) {
		pi.registerTool({
			name: "put",
			label: "put",
			description: [
				"Apply every change of a step to the project's files in one call. Nothing is written unless every section applies. Then the changed OCaml and Reason sources are formatted, their directories are built, and the first error is returned.",
				"`changes` is one text: lines NAME=DIRECTORY first, used as $NAME in paths, then one section for each change:",
				"== $NAME/file            the whole text of a file",
				"== $NAME/file @ name     the new text of the definition of name; in a dune file, of the stanza with that name",
				"== $NAME/file +          text to add at the end",
				"== $NAME/file ~          text to find, then a line ==>, then its replacement",
				'A line of a text cannot begin with "== ". Output is cut at 50KB or 2000 lines.',
			].join("\n"),
			promptSnippet: "Apply all the changes of a step to files in one call, then format and build them",
			parameters: Type.Object({
				changes: Type.String({
					description: "Lines NAME=DIRECTORY, then sections that begin with a line == PATH, == PATH @ NAME, == PATH + or == PATH ~",
				}),
			}),
			// It writes files and builds: not beside another call of the same message.
			executionMode: "sequential",
			async execute(_toolCallId, params, signal, _onUpdate, ctx) {
				if (!existsSync(join(ctx.cwd, "ocai"))) {
					throw new Error("There is no ./ocai in this project. Install it with `ocai bootstrap DIRECTORY`, then call put again.");
				}
				if (features.has("protect")) {
					const listed = protectedPaths(ctx.cwd);
					const given = pathsOfChanges(ctx.cwd, params.changes).filter((path) => listed.has(path));
					if (given.length > 0) {
						throw new Error(`Nothing was written: ${given.join(", ")} is listed in ${PROTECTED} and is not to be changed.`);
					}
				}
				const { code, output, stopped, left } = await run(ctx.cwd, ["put"], params.changes, signal);
				if (stopped !== undefined) {
					const said = output.trim() === "" ? "" : `\nBefore that it said:\n${await cut(output.trimEnd())}`;
					throw new Error(`put was stopped${left ? STILL_RUNS : ""}. Look at the files before you call it again.${said}`);
				}
				const text = await cut(output.trim() === "" ? `./ocai put printed nothing and ended with ${code}.` : output.trimEnd());
				// A failed call keeps its text: it says what was not written, or what does not build.
				return { content: [{ type: "text", text }], details: { code }, isError: code !== 0 };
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
		const written = new Set<string>();
		// What each file held before the message changed it. Where changes are
		// shown for review first, as an editor can, a call says that it worked
		// before the file has changed. Then there is nothing to look at yet.
		const held = new Map<string, string | undefined>();
		const holds = (cwd: string, path: string): string | undefined => {
			try {
				return readFileSync(join(cwd, path), "utf8");
			} catch {
				return undefined;
			}
		};
		/** The source or Dune file that a call writes, if it writes one. */
		const source = (cwd: string, call: { toolName: string; input: unknown }): string | undefined => {
			if (call.toolName !== "write" && call.toolName !== "edit") return undefined;
			const path = inProject(cwd, (call.input as { path?: unknown }).path);
			return path !== undefined && (/\.(ml|mli|re|rei)$/.test(path) || DUNE_FILES.includes(basename(path))) ? path : undefined;
		};

		// Where nothing can be built nothing is looked at, and the model is not
		// told that it is. Whoever started pi is, once.
		let missing: string | undefined;
		pi.on("session_start", async (_event, ctx) => {
			missing = !existsSync(join(ctx.cwd, "ocai")) ? "there is no ./ocai here" : !onPath("dune") ? "dune is not on the PATH of pi" : undefined;
			if (missing !== undefined && ctx.hasUI) ctx.ui.notify(`Changes are not formatted and built: ${missing}.`, "warning");
		});
		pi.on("before_agent_start", async (event, ctx) => {
			if (missing === undefined) event.systemPromptOptions.sections.after_changes = aboutCheck(ctx.cwd);
		});

		// Calls made by a script of another tool come through here too.
		pi.on("tool_call", async (event, ctx) => {
			const path = source(ctx.cwd, event);
			if (path !== undefined && !held.has(path)) held.set(path, holds(ctx.cwd, path));
			return undefined;
		});
		pi.on("tool_result", async (event, ctx) => {
			const path = event.isError ? undefined : source(ctx.cwd, event);
			if (path !== undefined) written.add(path);
			return undefined;
		});

		pi.on("message_end", async (event, ctx) => {
			const message = event.message;
			if (message.role === "assistant") {
				lastCall = message.content.filter((part) => part.type === "toolCall").at(-1)?.id;
				written.clear();
				held.clear();
				return undefined;
			}
			if (message.role !== "toolResult" || message.toolCallId !== lastCall) return undefined;
			// A later call of the same message may have moved or removed a file.
			const paths = [...written]
				.filter((path) => {
					const now = holds(ctx.cwd, path);
					return now !== undefined && now !== held.get(path);
				})
				.sort();
			written.clear();
			if (paths.length === 0 || missing !== undefined) return undefined;
			let said: string;
			try {
				const { code, output, stopped, left } = await run(ctx.cwd, ["put", "--after", ...paths], "", ctx.signal, CHECK_SECONDS);
				if (stopped !== undefined) {
					const when = stopped === "time" ? `after ${CHECK_SECONDS} s` : "with the work it was for";
					said = `The build was stopped ${when}${left ? STILL_RUNS : ""}: ${NOT_KNOWN}\n${output}`;
				} else if (output.trim() !== "") said = output;
				else if (code !== 0) said = `./ocai put --after ended with ${code} and said nothing: ${NOT_KNOWN}`;
				else return undefined;
			} catch (error) {
				said = `./ocai did not run, ${error instanceof Error ? error.message : error}: ${NOT_KNOWN}`;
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
			if (event.toolName !== "write" && event.toolName !== "edit") return undefined;
			const path = inProject(ctx.cwd, (event.input as { path?: unknown }).path);
			if (path === undefined || !protectedPaths(ctx.cwd).has(path)) return undefined;
			return { block: true, reason: `${path} is listed in ${PROTECTED} and is not to be changed.` };
		});
	}
}
