#!/bin/bash

input=$(cat)

session_id=$(echo "$input" | jq -r '.session_id // empty')
cwd=$(echo "$input" | jq -r '.cwd // empty')
transcript_path=$(echo "$input" | jq -r '.transcript_path // empty')

[ -z "$session_id" ] || [ -z "$cwd" ] && exit 0

branch=$(git -C "$cwd" branch --show-current 2>/dev/null || echo "")
timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

# Capture cmux workspace + surface context (if running inside cmux)
cmux_ws_id="${CMUX_WORKSPACE_ID:-}"
cmux_ws_name=""
cmux_surface_title=""
cmux_surface_index=0
if [ -n "$cmux_ws_id" ]; then
  cmux_tree=$(cmux tree --json 2>/dev/null)
  cmux_ws_name=$(echo "$cmux_tree" | jq -r '
    .windows[].workspaces[] | select(.panes[].surfaces[] | .here == true) | .title
  ' 2>/dev/null || echo "")
  cmux_surface_title=$(echo "$cmux_tree" | jq -r '
    .windows[].workspaces[].panes[].surfaces[] | select(.here == true) | .title // ""
  ' 2>/dev/null || echo "")
  # Position of this surface within its pane at close time. Best-effort layout
  # preservation: closing tabs right-to-left preserves order exactly; other
  # close orders converge toward 0 as remaining tabs shift left.
  cmux_surface_index=$(echo "$cmux_tree" | jq -r '
    .windows[].workspaces[].panes[].surfaces[] | select(.here == true) | (.index_in_pane // .index // 0)
  ' 2>/dev/null || echo "0")
  [ -z "$cmux_surface_index" ] && cmux_surface_index=0
  # Skip auto-generated titles — those shouldn't be re-applied on restore:
  #   "✳ "/"⠐ "     Claude-set (self-restores via `claude --resume`)
  #   "$cwd"         cmux default after a process exits (full path)
  #   "~/..."        cmux default using home-abbreviated path
  cwd_abbr="${cwd/#$HOME/~}"
  case "$cmux_surface_title" in
    "✳ "*|"⠐ "*|"$cwd"|"$cwd_abbr") cmux_surface_title="" ;;
  esac
fi

# Locate the session transcript
transcript=""
if [ -n "$transcript_path" ] && [ -f "$transcript_path" ]; then
  transcript="$transcript_path"
else
  # Fallback: construct path from cwd and session_id
  encoded_cwd=$(echo "$cwd" | sed 's|/|-|g')
  transcript="$HOME/.claude/projects/${encoded_cwd}/${session_id}.jsonl"
fi

# Extract session display name (customTitle from "type":"custom-title" entries)
name=""
if [ -f "$transcript" ]; then
  name=$(grep '"custom-title"' "$transcript" | tail -1 | grep -o '"customTitle":"[^"]*"' | sed 's/"customTitle":"//;s/"//')
fi

# Project root: first .cwd entry in the transcript. Live cwd at session-end can
# diverge from this if the user `cd`'d during the session — `claude --resume`
# only finds the session when invoked from the project root (where the jsonl
# is stored under ~/.claude/projects/<encoded>/). Fall back to live cwd.
project_cwd="$cwd"
if [ -f "$transcript" ]; then
  first_cwd=$(jq -r 'select(.cwd) | .cwd' "$transcript" 2>/dev/null | head -1)
  [ -n "$first_cwd" ] && project_cwd="$first_cwd"
fi

log="$HOME/.config/claude-personal/session-history.jsonl"
mkdir -p "$(dirname "$log")"

jq -n -c \
  --arg ts "$timestamp" \
  --arg id "$session_id" \
  --arg cwd "$project_cwd" \
  --arg branch "$branch" \
  --arg name "$name" \
  --arg wsid "$cmux_ws_id" \
  --arg wsname "$cmux_ws_name" \
  --arg stitle "$cmux_surface_title" \
  --argjson sidx "$cmux_surface_index" \
  '{ts:$ts, id:$id, cwd:$cwd, branch:$branch, name:$name, cmux_workspace_id:$wsid, cmux_workspace_name:$wsname, cmux_surface_title:$stitle, cmux_surface_index:$sidx}' \
  >> "$log"

# Auto-trim to last 50 entries
if [ "$(wc -l < "$log")" -gt 50 ]; then
  tail -50 "$log" > "$log.tmp" && mv "$log.tmp" "$log"
fi

exit 0
