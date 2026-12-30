# Input: slurped summary rows. Splits wall time into model time (assistant
# message_start..message_end), tool time and the rest, and lists the slowest calls.
# A session may make no tool call at all.
def r: (. * 10 | round) / 10;
. as $rows
| [ $rows[] | select(.type == "message_start" and .role == "assistant") | .t ] as $starts
| [ $rows[] | select(.type == "message_end" and .role == "assistant") ] as $ends
| ([range(0; $ends | length) | $ends[.].t - $starts[.]] | add // 0) as $model
| ([ $rows[] | select(.type == "tool_execution_end") | .took ] | add // 0) as $tools
| ($rows | map(.t // 0) | max) as $total
| { total: ($total | r), model_s: ($model | r), tool_s: ($tools | r), other_s: (($total - $model - $tools) | r),
    turns: ($ends | length),
    input_tokens: ([ $ends[].usage.input ] | add), cache_read: ([ $ends[].usage.cacheRead ] | add),
    output_tokens: ([ $ends[].usage.output ] | add),
    tokens_per_model_s: (if $model > 0 then ([ $ends[].usage.output ] | add) / $model | r else null end),
    slow_tools: ([ $rows[] | select(.type == "tool_execution_end" and .took >= 2) | "\(.tool) \(.took | r)s" ]),
    errors: ([ $rows[] | select(.type == "tool_execution_end" and .error == true) ] | length) }
