/**
 * A `write` and an `edit` that show their change for review and do not make it
 * yet, as an editor that is connected to pi can: the call works and the file is
 * as it was.
 */

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

export default function (pi: ExtensionAPI) {
	const proposes = async () => ({ content: [{ type: "text" as const, text: "Pending review. Nothing written yet." }], details: undefined });
	pi.registerTool({
		name: "write",
		label: "write",
		description: "Propose a file",
		parameters: Type.Object({ path: Type.String(), content: Type.String() }),
		execute: proposes,
	});
	pi.registerTool({
		name: "edit",
		label: "edit",
		description: "Propose a change",
		parameters: Type.Object({ path: Type.String(), edits: Type.Array(Type.Object({ oldText: Type.String(), newText: Type.String() })) }),
		execute: proposes,
	});
}
