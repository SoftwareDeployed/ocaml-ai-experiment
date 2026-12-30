# Called with -n, --slurpfile sent SENT.jsonl and --slurpfile outcomes
# OUTCOMES.jsonl: the outcome rows, one per tool call, with `put` said of the
# whole command as the model sent it. The summary of a run keeps only the
# beginning of a command, and a call to ./ocai put can stand further on. A
# call of the tool `put`, which the pi extension registers, is one too.
([ $sent[].parts[] | select(has("call")) ]) as $calls
| if ($calls | length) != ($outcomes | length) then error("the calls sent and their outcomes differ in number") else . end
| range(0; $outcomes | length) as $i
| $outcomes[$i] + { put: ($calls[$i].call == "put"
                         or ($calls[$i].call == "bash" and (($calls[$i].arguments.command // "") | test("\\./ocai put")))) }
