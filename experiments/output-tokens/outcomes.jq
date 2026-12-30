# Input: slurped summary rows of one attempt. One line per tool call: the
# tool, whether the call failed, and for a shell call whether it ran
# ./ocai put. The archive keeps this beside what the model sent.
. as $rows
| ([ $rows[] | select(.type == "tool_execution_end") | {key: .id, value: (.error // false)} ] | from_entries) as $failed
| $rows[]
| select(.type == "tool_execution_start")
| { tool, failed: ($failed[.id] // false),
    put: (.tool == "bash" and ((.args // "") | test("\\./ocai put"))) }
