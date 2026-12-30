# Input: raw Pi events of one session, one per line. Output: what the model
# sent, one assistant message per line: the tokens the API reported and every
# part with its text or its tool arguments. Tool results are left out.
select(.type == "message_end" and .message.role == "assistant")
| .message
| { output: .usage.output, reasoning: (.usage.reasoning // 0), ms: (.durationMs // null),
    parts: [ .content[]
             | if .type == "toolCall" then { call: .name, arguments }
               elif .type == "thinking" then { thinking: .thinking }
               else { text: (.text // "") } end ] }
