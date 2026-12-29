# Input: slurped raw Pi events of one session. What the edit and write calls
# cost, by the kind of file written, and how often a build failed on a
# converter that a deriver expects in scope. A message's seconds and output
# tokens are shared among its parts by their length, as in activity.jq.
# "given" is the part of the interfaces that the request of this task spells
# out: AuthSession.rei in full and the two signatures of server_builder.mli.
def size: ((.text // .thinking // (.arguments | tostring) // "") | length);
def kind:
  (.arguments.path // "") as $p
  | if ($p | test("(^|/)dune(-project)?$")) then "build_files"
    elif ($p | test("/test[^/]*/|_test\\.|Test\\.")) then "tests"
    elif ($p | test("\\.(rei|mli)$")) then "interfaces"
    else "implementations" end;
[ .[] | select(.type == "message_end" and .message.role == "assistant") | .message
  | (.content | map(size) | add // 0) as $all
  | . as $m
  | .content[]?
  | select(.type == "toolCall" and (.name == "edit" or .name == "write"))
  | { kind: kind,
      given: ((.arguments.path // "") | test("AuthSession\\.rei$|server_builder\\.mli$")),
      tokens: (if $all == 0 then 0 else ($m.usage.output * size / $all) end),
      seconds: (if $all == 0 then 0 else (($m.durationMs // 0) / 1000 * size / $all) end) } ] as $parts
| { written:
      ([ "interfaces", "implementations", "tests", "build_files" ]
       | map(. as $k
             | { key: $k,
                 value: { seconds: ([ $parts[] | select(.kind == $k) | .seconds ] | add // 0 | . * 10 | round / 10),
                          tokens: ([ $parts[] | select(.kind == $k) | .tokens ] | add // 0 | round) } })
       | from_entries),
    given_in_the_request:
      { seconds: ([ $parts[] | select(.given) | .seconds ] | add // 0 | . * 10 | round / 10),
        tokens: ([ $parts[] | select(.given) | .tokens ] | add // 0 | round) },
    # Did the first edit of both Auth implementations already open the
    # module of converters that the project's deriver needs?
    opens_the_converters_at_first_edit:
      ([ .[] | select(.type == "tool_execution_start" and (.toolName == "edit" or .toolName == "write")) ] as $edits
       | [ "native/Auth.ml", "js/Auth.re" ]
       | map(. as $file
             | ([ $edits[] | select(.args.path | endswith($file)) ] | first) as $first
             | $first != null and (($first.args | tostring) | test("Melange_json\\.Primitives")))
       | all),
    builds_failing_on_a_converter:
      ([ .[] | select(.type == "tool_execution_end" and .toolName == "bash")
         | [.result.content[]? | select(.type == "text") | .text] | join("\n")
         | select(test("Unbound value [a-z_]*_(of|to)_json")) ] | length) }
