/** Adds to the prompt by replacing the whole of it, as pi-ide does. */

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

export default function (pi: ExtensionAPI) {
	pi.on("before_agent_start", async (event) => ({ systemPrompt: `${event.systemPrompt}\n\nThere is an editor.` }));
}
