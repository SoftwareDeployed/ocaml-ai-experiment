/**
 * A `write` and an `edit` that show their change for review and do not make it
 * yet, as an editor that is connected to pi can: the call works and the file is
 * as it was. A second change goes on from the first, and `read_ide_draft` shows
 * the text under review. `accept` puts it on disk, as somebody does in the
 * editor, and so does the end of the agent's work for the file that ACCEPT names.
 */

import { mkdir, readFile, writeFile } from "node:fs/promises";
import { dirname, resolve } from "node:path";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { createEditToolDefinition, createReadToolDefinition, createWriteToolDefinition } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

export default function (pi: ExtensionAPI) {
	const drafts = new Map<string, string>();
	const text = async (path: string) => Buffer.from(drafts.get(path) ?? (await readFile(path)));
	const propose = async (path: string, proposal: string) => void drafts.set(path, proposal);
	const pending = { content: [{ type: "text" as const, text: "Pending review. Nothing written yet." }], details: undefined };
	const cwd = process.cwd();
	pi.registerTool({
		...createWriteToolDefinition(cwd),
		async execute(id, input, signal, update, ctx) {
			await createWriteToolDefinition(cwd, { operations: { mkdir: async () => {}, writeFile: propose } }).execute(id, input, signal, update, ctx);
			return pending;
		},
	});
	pi.registerTool({
		...createEditToolDefinition(cwd),
		async execute(id, input, signal, update, ctx) {
			const operations = { access: async (path: string) => void (await text(path)), readFile: text, writeFile: propose };
			await createEditToolDefinition(cwd, { operations }).execute(id, input, signal, update, ctx);
			return pending;
		},
	});
	const accept = async (path: string) => {
		const file = resolve(cwd, path);
		await mkdir(dirname(file), { recursive: true });
		await writeFile(file, drafts.get(file) ?? "");
		drafts.delete(file);
	};
	pi.registerTool({
		name: "accept",
		label: "accept",
		description: "Accept a change that is under review",
		parameters: Type.Object({ path: Type.String() }),
		async execute(_id, { path }) {
			await accept(path);
			return { content: [{ type: "text" as const, text: `${path} is saved.` }], details: undefined };
		},
	});
	const later = process.env.ACCEPT;
	pi.on("agent_settled", async () => {
		if (later !== undefined && drafts.has(resolve(cwd, later))) await accept(later);
	});
	const access = async (path: string) => {
		if (!drafts.has(path)) throw new Error(`No draft of ${path}`);
	};
	pi.registerTool({ ...createReadToolDefinition(cwd, { autoResizeImages: false, operations: { access, readFile: text } }), name: "read_ide_draft", label: "read draft" });
}
