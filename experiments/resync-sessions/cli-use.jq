# Input: slurped raw Pi events of one session. How the CLI and Dream were
# used, counted from the full commands. calls.tsv shows only the first 160
# characters of each command, which hides the later commands of a chained call.
[ .[] | select(.type == "tool_execution_start") ] as $calls
| [ $calls[] | select(.toolName == "bash") | .args.command | gsub("\n"; " ") ] as $bash
| [ $bash[] | scan("\\./ocai show [^;&]*") ] as $shows
| { calls_using_cli: ([ $bash[] | select(test("\\./ocai ")) ] | length),
    cli_commands:
      ([ $bash[] | scan("\\./ocai [a-z]+") ] | group_by(.)
       | map({key: (.[0] | sub("\\./ocai "; "")), value: length}) | from_entries),
    show_commands: ($shows | length),
    show_cut_down: ([ $shows[] | select(test("\\| *(head|cut|grep|sed|tail|awk|rg)")) ] | length),
    searches_of_dream:
      ([ $bash[] | select(test("(rg|grep) [^;&]*(query dream\\)|lib/dream|dream\\.mli)")) ] | length),
    reads_of_dream_sources:
      ([ $calls[] | select(.toolName == "read") | .args.path | select(test("lib/dream/.*\\.ml$")) ] | length),
    # Calls that read or search the sources of the JSON deriver.
    calls_into_deriver_sources:
      ([ $calls[] | ((.args.command // .args.path // "") | gsub("\n"; " "))
         | select(test("melange-json[a-z-]*(\\)|/)[^ ]*ppx|ppx_deriving_json")) ] | length),
    # The same after the first edit: going back to see what the deriver does
    # with a type that is already written.
    calls_into_deriver_sources_after_first_edit:
      (([ $calls | to_entries[] | select(.value.toolName == "edit" or .value.toolName == "write") | .key ] | first) as $first
       | if $first == null then 0
         else ([ $calls[$first:][] | ((.args.command // .args.path // "") | gsub("\n"; " "))
                 | select(test("melange-json[a-z-]*(\\)|/)[^ ]*ppx|ppx_deriving_json")) ] | length) end),
    # Calls that print, by hand, what a preprocessor generated.
    calls_printing_generated_code:
      ([ $bash[] | select(test("-dsource|describe pp")) ] | length),
    # Reads of an implementation file of any installed library.
    reads_of_library_sources:
      ([ $calls[] | select(.toolName == "read") | .args.path | select(test("/lib/[^ ]*\\.ml$")) ] | length) }
