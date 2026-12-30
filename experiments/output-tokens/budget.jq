# Input: slurped lines of `ocai tokens --session --json`, one per session.
# Output: the median of every row over the sessions, as a Markdown table with
# each row's share of the median total.
#   ./ocai tokens --session --json SENT.jsonl... | jq -s -r -f budget.jq
def median: sort | if length % 2 == 1 then .[(length - 1) / 2] else (.[length / 2 - 1] + .[length / 2]) / 2 end;
. as $all
| ([ $all[].reported ] | median) as $total
| "| What the model wrote | Tokens | Share |", "| --- | ---: | ---: |",
  ( $all[0].tokens | keys_unsorted[] | . as $key
    | ([ $all[].tokens[$key] ] | median) as $m
    | "| \($key) | \($m | round) | \(($m / $total * 1000 | round) / 10)% |" ),
  "", "\($all | length) sessions; median \($total | round) output tokens and \([ $all[].calls ] | median) tool calls a session"
