/**
 * A `write` that shows its change for review and does not make it yet, as an
 * editor that is connected to pi can: the call works and the file is as it was.
 */

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

export default function (pi: ExtensionAPI) {
	pi.registerTool({
		name: "write",
		label: "write",
		description: "Propose a file",
		parameters: Type.Object({ path: Type.String(), content: Type.String() }),
		async execute() {
			return { content: [{ type: "text", text: "Pending review. Nothing written yet." }], details: undefined };
		},
	});
}
