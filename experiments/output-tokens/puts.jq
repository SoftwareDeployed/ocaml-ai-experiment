# Input: the slurped events of one attempt. One line for each call of put, as
# the tool `put` or in a shell command that names ./ocai put, with what put
# itself said, read in the output of the call:
#   refused    nothing was written: a section did not apply
#   formatter  written, and the formatter could not read a file
#   build      written, and the build of what changed failed
#   done       none of these
# and with whether the call as a whole ended in an error. For a shell command
# that is the status of its last command, which is often not put: a test that
# runs after it, or a pipe into head. So only `put` says how put ended. A
# command that hides its output hides this too.
(map(select(.type == "tool_execution_start")) | map({ key: .toolCallId, value: . }) | from_entries) as $starts
| [ .[] | select(.type == "tool_execution_end") ]
| to_entries[]
| .key as $i
| .value as $end
| $starts[$end.toolCallId] as $start
| (($start.args // {}).command // "") as $command
| select($start.toolName == "put" or ($start.toolName == "bash" and ($command | test("\\./ocai put"))))
| (($end.result.content // []) | map(.text // "") | join("")) as $out
| { call: ($i + 1),
    how: (if $start.toolName == "put" then "tool" else "shell" end),
    put: (if ($out | test("ocai: nothing was written")) then "refused"
          elif ($out | test("could not format:")) then "formatter"
          elif ($out | test("dune build [^\n]* failed:|does not compile:")) then "build"
          else "done" end),
    call_failed: ($end.isError // false) }
