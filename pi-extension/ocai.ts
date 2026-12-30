/**
 * ocai for pi: three things the harness can do better than a shell command.
 *
 *   put      a tool that takes every change of a step as one text and gives it
 *            to `./ocai put`, which writes, formats and builds. As a tool it
 *            has no here-document to quote and no shell variable to set.
 *   check    after the `write` and `edit` calls of a message, format the
 *            OCaml, Reason and Dune files they changed, build their
 *            directories, and add the first error to the message's last
 *            result, so that no call is needed to see it.
 *   protect  refuse a `write`, an `edit` or a `put` that would change a file
 *            listed in `.ocai-protected`, under whatever name: links are
 *            followed. The shell can still change it.
 *
 * OCAI_PI selects them, as in OCAI_PI=put or OCAI_PI=check,protect. Without it
 * all three are on. The project needs `./ocai`, which `ocai bootstrap` puts
 * there.
 *
 * Load it with `pi -e pi-extension/ocai.ts`, or copy it to `.pi/extensions/`.
 */

import { spawn } from "node:child_process";
import { existsSync, readFileSync, realpathSync } from "node:fs";
import { mkdtemp, writeFile } from "node:fs/promises";
import { homedir, tmpdir } from "node:os";
import { basename, dirname, isAbsolute, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { DEFAULT_MAX_BYTES, DEFAULT_MAX_LINES, formatSize, truncateHead } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

const features = new Set(
	(process.env.OCAI_PI ?? "put,check,protect")
		.split(",")
		.map((name) => name.trim())
		.filter((name) => name !== ""),
);

const PROTECTED = ".ocai-protected";
const DUNE_FILES = ["dune", "dune-project", "dune-workspace"];

/** Run `./ocai` in the project without a shell, with `input` on standard input. */
function ocai(cwd: string, args: string[], input: string, signal?: AbortSignal): Promise<{ code: number; output: string }> {
	return new Promise((done, failed) => {
		const child = spawn("./ocai", args, { cwd, signal, stdio: ["pipe", "pipe", "pipe"] });
		let out = "";
		let err = "";
		child.stdout.on("data", (chunk) => (out += chunk));
		child.stderr.on("data", (chunk) => (err += chunk));
		child.on("error", failed);
		// What was written comes before what went wrong, as on a terminal.
		child.on("close", (code) => done({ code: code ?? 1, output: out + err }));
		child.stdin.on("error", () => {});
		child.stdin.end(input);
	});
}

/**
 * One `./ocai put` at a time in a project: a script of another tool may call
 * `put` several times at once, Dune holds a lock on its build directory, and a
 * file is not to change under a formatter.
 */
const turns = new Map<string, Promise<unknown>>();
function inTurn<T>(cwd: string, work: () => Promise<T>): Promise<T> {
	const mine = (turns.get(cwd) ?? Promise.resolve()).then(work, work);
	turns.set(
		cwd,
		mine.catch(() => undefined),
	);
	return mine;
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

export default function (pi: ExtensionAPI) {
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
				const { code, output } = await inTurn(ctx.cwd, () => ocai(ctx.cwd, ["put"], params.changes, signal));
				const text = await cut(output.trim() === "" ? "Nothing to report." : output.trimEnd());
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

		// Calls made by a script of another tool come through here too.
		pi.on("tool_result", async (event, ctx) => {
			if (event.isError || (event.toolName !== "write" && event.toolName !== "edit")) return undefined;
			const path = inProject(ctx.cwd, (event.input as { path?: unknown }).path);
			if (path !== undefined && (/\.(ml|mli|re|rei)$/.test(path) || DUNE_FILES.includes(basename(path)))) written.add(path);
			return undefined;
		});

		pi.on("message_end", async (event, ctx) => {
			const message = event.message;
			if (message.role === "assistant") {
				lastCall = message.content.filter((part) => part.type === "toolCall").at(-1)?.id;
				written.clear();
				return undefined;
			}
			if (message.role !== "toolResult" || message.toolCallId !== lastCall) return undefined;
			// A later call of the same message may have moved or removed a file.
			const paths = [...written].filter((path) => existsSync(join(ctx.cwd, path))).sort();
			written.clear();
			if (paths.length === 0 || ctx.signal?.aborted || !existsSync(join(ctx.cwd, "ocai"))) return undefined;
			const { output } = await inTurn(ctx.cwd, () => ocai(ctx.cwd, ["put", "--after", ...paths], "", ctx.signal));
			if (output.trim() === "") return undefined;
			// The calls themselves worked: their results stay, and what the formatter
			// and the build said comes after the last, which may be of another tool.
			const text = `After the changes of this message:\n${await cut(output.trimEnd())}`;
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
