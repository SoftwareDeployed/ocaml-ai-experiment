/**
 * A `write` and an `edit` that show their change for review and do not make it
 * yet, as an editor that is connected to pi can: the call works and the file is
 * as it was. A second change goes on from the first, and `read_ide_draft` shows
 * the text under review.
 */

import { readFile } from "node:fs/promises";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { createEditToolDefinition, createReadToolDefinition, createWriteToolDefinition } from "@earendil-works/pi-coding-agent";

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
	const access = async (path: string) => {
		if (!drafts.has(path)) throw new Error(`No draft of ${path}`);
	};
	pi.registerTool({ ...createReadToolDefinition(cwd, { autoResizeImages: false, operations: { access, readFile: text } }), name: "read_ide_draft", label: "read draft" });
}
