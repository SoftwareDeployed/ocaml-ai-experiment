# Input: slurped Pi events, each stamped with arrival time in ._t.
# $start: epoch seconds immediately before the agent process was launched.
def r: (. * 1000 | round) / 1000;
($start | tonumber) as $t0
| . as $all
| ([$all[] | select(.type == "tool_execution_start") | {key: (.toolCallId | tostring), value: ._t}]
   | from_entries) as $began
| {counts: ($all | group_by(.type) | map({key: .[0].type, value: length}) | from_entries)},
  ( $all[]
    | select(.type | test("update|delta") | not)
    | { t: ((._t - $t0) | r),
        type,
        role: .message.role,
        stop: .message.stopReason,
        usage: (.message.usage | if type == "object" then {input, output, cacheRead} else null end),
        parts: (.message.content
                | if type == "array" then map(
                    if .type == "toolCall" then "call " + (.name // "?")
                    elif .type == "text" then "text " + (.text | length | tostring) + " chars"
                    else .type end)
                  else null end),
        tool: .toolName,
        id: (if (.type | test("^tool_execution")) then (.toolCallId | tostring) else null end),
        args: (.args | if type == "object" then ((.command // .path // tostring) | .[0:200]) else null end),
        took: (if .type == "tool_execution_end"
               then ((._t - ($began[.toolCallId | tostring] // ._t)) | r) else null end),
        error: (if .type == "tool_execution_end" then .isError else null end) }
    | with_entries(select(.value != null)) )
