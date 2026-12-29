# Input: slurped summary rows. One line per tool call: start time, duration
# and the first 160 characters of the command or path.
. as $rows
| ([ $rows[] | select(.type == "tool_execution_end") | {key: .id, value: .took} ] | from_entries) as $took
| $rows[]
| select(.type == "tool_execution_start")
| [ (.t | tostring), (($took[.id] // 0) | tostring),
    (.tool + " " + ((.args // "") | gsub("[\n\t]"; " ") | .[0:160])) ]
| @tsv
