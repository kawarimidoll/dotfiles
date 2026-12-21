#!/bin/sh
# Stop hook: block a final message whose prose is not Japanese and ask for a rewrite.
# Code blocks, inline code and URLs are ignored; short replies (< 80 letters) pass.
# English counts per word, not per letter: identifier-heavy Japanese bullets would
# otherwise drown in letters.
# stop_hook_active limits the rewrite to one round.
jq -c '
  if .stop_hook_active then empty else
  (.last_assistant_message // "")
  | gsub("```[\\s\\S]*?```"; "") | gsub("`[^`\n]*`"; "") | gsub("https?://\\S+"; "")
  | (gsub("[^\\p{Hiragana}\\p{Katakana}\\p{Han}]"; "") | length) as $ja
  | (gsub("[^A-Za-z]"; "") | length) as $en
  | ([scan("[A-Za-z]+")] | length) as $words
  | if ($ja + $en) >= 80 and $ja < ($ja + $words) * 0.2
    then {decision: "block", reason: "最終応答が日本語になっていません。同じ内容を日本語（です・ます調）で書き直してください。"}
    else empty end
  end'
