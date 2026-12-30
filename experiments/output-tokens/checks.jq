# Input: the slurped events of one attempt whose session had the check of the
# pi extension: a formatter and a build after the write and edit calls of a
# message. One line for each check, with what it said:
#   formatter  the formatter could not read a file
#   build      the build of what changed failed
#   done       neither
# with the first error, and with the seconds it took, which no tool call holds.
# The check stands in the result as the model is given it, the message, and not
# in the event that ends the call.
"After the changes of this message:" as $heading
| [ .[] | select(.type == "tool_execution_end" or (.type == "message_end" and .message.role == "toolResult")) ] as $ends
| range(0; $ends | length) as $i
| $ends[$i]
| select(.type == "message_end")
| ((.message.content // []) | map(.text // "") | last // "") as $said
| select($said | startswith($heading))
| { check: (if ($said | test("could not format:")) then "formatter"
            elif ($said | test("dune build [^\n]* failed:|does not compile:")) then "build"
            else "done" end),
    error: ([ $said | split("\n")[] | select(test("^Error")) ] | first),
    seconds: (((._t - $ends[$i - 1]._t) * 10 | round) / 10) }
