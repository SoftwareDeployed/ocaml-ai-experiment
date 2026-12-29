# Input: slurped results.json files of several runs, in run order. Statistics
# over every pair in which both submissions pass. A difference is plain minus
# CLI, so a positive one favours the CLI. Usage:
#   jq -s -f pooled.jq run1/results.json run2/results.json ...
def median: sort | if length == 0 then null
  elif length % 2 == 1 then .[(length - 1) / 2]
  else (.[length / 2 - 1] + .[length / 2]) / 2 end;
# Medians are taken on whole tenths (or thousandths), so that a half rounds
# the same way whatever the floating-point noise of the inputs.
def median_at(n): map(. * n | round) | median | if . == null then null else round / n end;
def choose(n; k): reduce range(0; k) as $i (1; . * (n - $i) / ($i + 1));
. as $runs
| [ $runs[].pairs[] | select(.speedup != null) ] as $ok
| def row(f):
    { plain: ([ $ok[].plain | f ] | median_at(10)),
      cli: ([ $ok[].ocai | f ] | median_at(10)),
      pairs_lower_with_cli: ([ $ok[] | select((.plain | f) > (.ocai | f)) ] | length),
      median_difference: ([ $ok[] | (.plain | f) - (.ocai | f) ] | median_at(10)) };
  ($ok | length) as $n
  | ([ $ok[] | select(.saved_s > 0) ] | length) as $ahead
  | ([ $ahead, $n - $ahead ] | max) as $k
  | { runs: [ $runs[].summary | { pairs: .comparable_pairs, cli_ahead: .ocai_faster_in, median_plain_s, median_cli_s: .median_ocai_s, median_saved_s, median_speedup } ],
      pairs: $n,
      cli_ahead: $ahead,
      median_saved_s: ([ $ok[].saved_s ] | median_at(10)),
      mean_saved_s: ([ $ok[].saved_s ] | add / length | . * 10 | round / 10),
      # Standard deviation of the differences between the arms of a pair.
      sd_saved_s:
        ([ $ok[].saved_s ] | (add / length) as $mean
         | (map(. - $mean | . * .) | add) / (length - 1) | sqrt | . * 10 | round / 10),
      median_speedup: ([ $ok[].speedup ] | median_at(1000)),
      # With no real difference, how often a split at least this lopsided comes up.
      chance_of_this_split:
        (([ range($k; $n + 1) | choose($n; .) ] | add) * 2 / pow(2; $n) | if . > 1 then 1 else . end
         | . * 10000 | round / 10000),
      seconds:
        { whole_session: row(.seconds),
          to_the_first_edit: row(.first_edit_s),
          writing: row(.activity.writing.seconds),
          reading: row(.activity.reading.seconds),
          building: row(.activity.building.seconds),
          # A call that builds and then looks something up counts as building,
          # so the two are also given together.
          reading_and_building: row(.activity.reading.seconds + .activity.building.seconds),
          other: row(.activity.other.seconds),
          inside_tools: row(.tool_s) },
      # Output tokens measure the work without the speed of the API.
      output_tokens:
        { whole_session: row(.output_tokens),
          writing: row(.activity.writing.tokens),
          reading: row(.activity.reading.tokens),
          building: row(.activity.building.tokens),
          reading_and_building: row(.activity.reading.tokens + .activity.building.tokens),
          other: row(.activity.other.tokens) },
      seconds_written:
        { interfaces: row(.written.interfaces.seconds),
          implementations: row(.written.implementations.seconds),
          tests: row(.written.tests.seconds),
          build_files: row(.written.build_files.seconds) },
      given_in_the_request:
        ([ $ok[] | .plain, .ocai ] as $sessions
         | { sessions: ($sessions | length),
             min_s: ([ $sessions[].given_in_the_request.seconds ] | min),
             median_s: ([ $sessions[].given_in_the_request.seconds ] | median_at(10)),
             max_s: ([ $sessions[].given_in_the_request.seconds ] | max),
             median_percent_of_session:
               ([ $sessions[] | .given_in_the_request.seconds / .seconds * 100 ] | median_at(10)) }),
      test_lines_added:
        ([ $ok[] | .plain, .ocai | .test_lines_added ] | { min: min, max: max }),
      output_tokens_per_model_second:
        [ $runs[] | [ .pairs[] | .plain, .ocai | .output_tokens / .model_s ]
          | { min: (min | . * 10 | round / 10), median: median_at(10), max: (max | . * 10 | round / 10) } ] }
