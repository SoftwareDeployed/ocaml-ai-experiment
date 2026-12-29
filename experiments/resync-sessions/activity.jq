# Input: slurped raw Pi events of one session. Where the model's time went.
# Each assistant message's seconds (request sent to message complete) and
# output tokens are shared among its parts by their length, and a part counts
# by what it does:
#   writing   an edit or write call
#   building  a shell call that builds, runs a test or runs a built program
#   reading   every other tool call: read, ls, searches, the CLI
#   other     reasoning text and messages to the user
# The four sum to the session without its tool time and start-up.
def kind:
  if .type == "toolCall" then
    (if .name == "edit" or .name == "write" then "writing"
     elif .name == "bash"
          and ((.arguments.command // "") | test("dune (build|test|exec)|\\./_build/|node --test|\\./ocai (check|test|verify)"))
     then "building"
     else "reading" end)
  else "other" end;
def size: ((.text // .thinking // (.arguments | tostring) // "") | length);
[ .[] | select(.type == "message_end" and .message.role == "assistant") | .message
  | (.content | map(size) | add // 0) as $all
  | . as $m
  | .content[]?
  | { kind: kind,
      tokens: (if $all == 0 then 0 else ($m.usage.output * size / $all) end),
      seconds: (if $all == 0 then 0 else (($m.durationMs // 0) / 1000 * size / $all) end) } ] as $parts
| [ "writing", "reading", "building", "other" ]
| map(. as $k
      | { key: $k,
          value: { seconds: ([ $parts[] | select(.kind == $k) | .seconds ] | add // 0 | . * 10 | round / 10),
                   tokens: ([ $parts[] | select(.kind == $k) | .tokens ] | add // 0 | round) } })
| from_entries
