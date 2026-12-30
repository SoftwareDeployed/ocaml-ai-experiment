/**
 * A model that follows a script, to test the extension in a real session of
 * pi without a model or a network.
 *
 * SCRIPT names a JSON file: a list of messages, each a list of calls
 * { "call": NAME, "arguments": {...} }. After the last one the model says that
 * it is done. SEEN names the file that gets the tool results as the model is
 * given them, which is what the extension is there to change. TOLD, if set,
 * names the file that gets the section of its instructions about the check.
 */

import { appendFileSync, readFileSync, writeFileSync } from "node:fs";
import { fauxAssistantMessage, fauxProvider, fauxText, fauxToolCall } from "@earendil-works/pi-ai";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

type Call = { call: string; arguments: Record<string, unknown> };

export default function (pi: ExtensionAPI) {
	const script = JSON.parse(readFileSync(process.env.SCRIPT ?? "", "utf8")) as Call[][];
	const seen = process.env.SEEN ?? "";
	let shown = 0;

	/** Write down the results that came since the last request. */
	const record = (messages: readonly { role: string }[]) => {
		if (process.env.TOLD) {
			const told = /<after_changes>\n?([\s\S]*?)\n?<\/after_changes>/.exec(JSON.stringify(messages.filter((message) => message.role === "system")).replaceAll("\\n", "\n"));
			writeFileSync(process.env.TOLD, `${told?.[1] ?? "nothing"}\n`);
		}
		const results = messages.filter((message) => message.role === "toolResult") as unknown as {
			toolName: string;
			isError: boolean;
			content: { type: string; text?: string }[];
		}[];
		for (const result of results.slice(shown)) {
			appendFileSync(seen, `${result.toolName}${result.isError ? " failed" : ""}\n`);
			for (const part of result.content) {
				for (const line of (part.text ?? "").trimEnd().split("\n")) appendFileSync(seen, `  ${line}`.trimEnd() + "\n");
			}
		}
		shown = results.length;
	};

	const model = fauxProvider({ provider: "scripted", models: [{ id: "script" }] });
	model.setResponses([
		...script.map((calls) => (context: { messages: readonly { role: string }[] }) => {
			record(context.messages);
			return fauxAssistantMessage(calls.map((call) => fauxToolCall(call.call, call.arguments as never)));
		}),
		(context: { messages: readonly { role: string }[] }) => {
			record(context.messages);
			return fauxAssistantMessage(fauxText("Done."));
		},
	]);
	pi.registerProvider(model.provider);
}
