claude-restore() {
  local count="$1"
  local log="$HOME/.config/claude-personal/session-history.jsonl"

  if [ ! -f "$log" ]; then
    echo "No session history found yet. Close some Claude Code sessions first."
    return 1
  fi

  local limit=""
  if [ -n "$count" ]; then
    limit="| .[:${count}]"
  fi

  # Show unique sessions (deduplicated by session ID, most recent first)
  echo ""
  jq -r -s '
    sort_by(.ts) | reverse
    | reduce .[] as $e ([]; if [.[] | .id] | index($e.id) | not then . + [$e] else . end)
    '"$limit"'
    | to_entries[]
    | (if (.value.name // "" | length) > 0 then .value.name else .value.id end) as $name
    | "\(.key + 1)) \($name)  \(.value.cwd)  [\(.value.branch // "no branch")]"
      + (if (.value.cmux_workspace_name // "" | length) > 0 then "  (\(.value.cmux_workspace_name))" else "" end)
      + "\n   claude --resume \($name)\n"
  ' "$log" 2>/dev/null

  if [ $? -ne 0 ]; then
    echo "Error reading session history."
    return 1
  fi
}

claude-restore-cmux() {
  local count="$1"
  local log="$HOME/.config/claude-personal/session-history.jsonl"
  local sidecar="$HOME/.config/claude-personal/cmux-restore-pending.json"

  if ! command -v cmux &>/dev/null; then
    echo "cmux not found on PATH."
    return 1
  fi

  if ! cmux list-workspaces &>/dev/null; then
    echo "cmux is not running."
    return 1
  fi

  if [ -z "$count" ]; then
    if [ -f "$sidecar" ]; then
      _claude_restore_cmux_bulk
      return $?
    fi
    echo "Usage: claude-restore-cmux [N]"
    echo "  N        Restore the last N closed sessions (ad-hoc mode)."
    echo "  no arg   Restore from pending bulk snapshot at:"
    echo "             $sidecar"
    return 1
  fi

  if [ ! -f "$log" ]; then
    echo "No session history found yet. Close some Claude Code sessions first."
    return 1
  fi

  if [ -f "$sidecar" ]; then
    echo "note: a pending bulk-restore sidecar exists; ignoring it because you passed N."
    echo "      Run 'claude-restore-cmux' without args to use the sidecar instead."
    echo ""
  fi

  # Setup run log (kept so the preview + grouped JSON can be referenced later
  # if something goes wrong during the restore).
  local run_log_dir="$HOME/Library/Logs/claude-restore-cmux"
  mkdir -p "$run_log_dir"
  local run_log="$run_log_dir/$(date +%Y-%m-%dT%H-%M-%S).log"

  # Save current workspace so we can return to it
  local original_ws
  original_ws=$(cmux list-workspaces 2>/dev/null | grep '\[selected\]' | awk '{print $2}')

  # Read sessions, deduplicate, take last N, group by workspace
  local grouped
  grouped=$(jq -s '
    sort_by(.ts) | reverse
    | reduce .[] as $e ([]; if [.[] | .id] | index($e.id) | not then . + [$e] else . end)
    | .[:'"$count"']
    | group_by(.cmux_workspace_id // "")
    | map({
        workspace_name: (.[0].cmux_workspace_name // ""),
        sessions: ([.[] | {id, cwd, name, branch, cmux_surface_title: (.cmux_surface_title // ""), cmux_surface_index: (.cmux_surface_index // 0)}] | sort_by(.cmux_surface_index))
      })
  ' "$log" 2>/dev/null)

  if [ -z "$grouped" ] || [ "$grouped" = "null" ]; then
    echo "Error reading session history."
    return 1
  fi

  local total num_workspaces
  num_workspaces=$(echo "$grouped" | jq 'length')
  total=$(echo "$grouped" | jq '[.[].sessions | length] | add')

  # Preview goes to terminal + run log; the full grouped JSON is log-only
  # (too noisy for terminal, but useful for reconstruction if restore fails).
  {
    echo "Run log: $run_log"
    echo ""
    echo "$grouped" | jq -r '
      .[] |
      (if .workspace_name == "" then "Ungrouped" else .workspace_name end) as $ws |
      "Workspace: \($ws) (\(.sessions | length) sessions)" +
      (.sessions | to_entries | map(
        "\n  \(.key + 1)) \(if (.value.name // "" | length) > 0 then .value.name else .value.id end)  \(.value.cwd)  [\(.value.branch // "no branch")]" +
        (if (.value.cmux_surface_title // "" | length) > 0 then "  tab=\"\(.value.cmux_surface_title)\"" else "" end)
      ) | join("")) + "\n"
    '
  } | tee "$run_log"

  {
    echo "Grouped session JSON (full):"
    echo "$grouped" | jq .
  } >> "$run_log"

  echo "Restore $total sessions across $num_workspaces workspaces? [y/N]"
  read -r confirm
  if [[ "$confirm" != [yY] ]]; then
    echo "Cancelled." | tee -a "$run_log"
    _claude_restore_prune_logs "$run_log_dir"
    return 0
  fi

  {
    local -a rename_queue=()

    while IFS= read -r group; do
      local ws_name
      ws_name=$(jq -r '.workspace_name' <<<"$group")
      [ "$ws_name" = "" ] && ws_name="Restored sessions"

      local first=true
      local ws_ref=""

      while IFS= read -r session; do
        local sid scwd stitle surf_ref
        sid=$(jq -r 'if (.name // "" | length) > 0 then .name else .id end' <<<"$session")
        scwd=$(jq -r '.cwd' <<<"$session")
        stitle=$(jq -r '.cmux_surface_title // ""' <<<"$session")

        [ ! -d "$scwd" ] && scwd="$HOME"

        surf_ref=""
        if [ "$first" = true ]; then
          ws_ref=$(cmux new-workspace --cwd "$scwd" --command "claude --resume ${(q)sid}" | awk '{print $2}')

          if [ -z "$ws_ref" ]; then
            echo "  !! new-workspace returned no ws_ref for $sid; skipping rest of group"
            break
          fi

          cmux rename-workspace --workspace "$ws_ref" -- "$ws_name" >/dev/null 2>&1

          # First surface is the only one in this new workspace; look it up via tree
          surf_ref=$(cmux tree --json 2>/dev/null | jq -r \
            --arg ws "$ws_ref" \
            '.windows[].workspaces[] | select(.ref == $ws) | .panes[].surfaces[].ref' | head -1)

          first=false
        else
          surf_ref=$(cmux new-surface --workspace "$ws_ref" | awk '{print $2}')

          if [ -z "$surf_ref" ]; then
            echo "  !! new-surface returned no surf_ref for $sid; skipping"
            continue
          fi

          # cmux new-surface prepends; reorder to the recorded cmux_surface_index
          # so the layout is at least consistent. Best-effort only — the source
          # signal collapses toward 0 when multiple tabs close left-to-right, so
          # don't expect exact original positions in ad-hoc mode.
          local target_idx
          target_idx=$(jq -r '.cmux_surface_index // 0' <<<"$session")
          cmux reorder-surface --workspace "$ws_ref" --surface "$surf_ref" --index "$target_idx" >/dev/null 2>&1

          cmux send --workspace "$ws_ref" --surface "$surf_ref" -- "cd ${(q)scwd} && claude --resume ${(q)sid}"$'\n' >/dev/null 2>&1
        fi

        if [ -n "$stitle" ]; then
          echo "  $ws_ref $surf_ref <- $sid ($scwd)  tab=\"$stitle\""
          rename_queue+=("$ws_ref"$'\x1f'"$surf_ref"$'\x1f'"$stitle")
        else
          echo "  $ws_ref $surf_ref <- $sid ($scwd)"
        fi
      done < <(jq -c '.sessions[]' <<<"$group")
    done < <(jq -c '.[]' <<<"$grouped")

    if (( ${#rename_queue[@]} > 0 )); then
      echo ""
      echo "Restoring ${#rename_queue[@]} manually-named tabs..."
      local entry rq_ws rq_surf rq_title
      for entry in "${rename_queue[@]}"; do
        IFS=$'\x1f' read -r rq_ws rq_surf rq_title <<<"$entry"
        if cmux rename-tab --workspace "$rq_ws" --surface "$rq_surf" "$rq_title" >/dev/null 2>&1; then
          echo "  $rq_surf -> \"$rq_title\""
        else
          echo "  !! failed: $rq_surf -> \"$rq_title\""
        fi
      done
    fi

    echo ""
    echo "Restored $total sessions across $num_workspaces workspaces."
  } 2>&1 | tee -a "$run_log"

  if [ -n "$original_ws" ]; then
    cmux select-workspace --workspace "$original_ws" 2>/dev/null
  fi

  _claude_restore_prune_logs "$run_log_dir"
}

_claude_restore_prune_logs() {
  local log_dir="$1"
  command ls -t "$log_dir"/*.log 2>/dev/null | tail -n +6 | while IFS= read -r f; do
    rm -f "$f"
  done
}

# Snapshot every live cmux terminal surface together with the Claude session
# running in it, write that to the sidecar, then send /exit to each session.
# Pair with `claude-restore-cmux` (no args) after relaunching cmux to restore
# positions.
claude-cmux-close-all() {
  local sidecar="$HOME/.config/claude-personal/cmux-restore-pending.json"
  local sidecar_tmp="${sidecar}.tmp"

  if ! command -v cmux &>/dev/null; then
    echo "cmux not found on PATH."
    return 1
  fi
  if ! cmux list-workspaces &>/dev/null; then
    echo "cmux is not running."
    return 1
  fi

  if [ -f "$sidecar" ]; then
    local snap_ts total_count populated_count
    snap_ts=$(jq -r '.snapshot_ts // ""' "$sidecar" 2>/dev/null)
    total_count=$(jq -r '.traversal | length' "$sidecar" 2>/dev/null)
    populated_count=$(jq -r '[.traversal[] | select((.session_id // "") | length > 0)] | length' "$sidecar" 2>/dev/null)
    echo "Existing sidecar at $sidecar:"
    echo "  snapshot_ts:       ${snap_ts:-<unset>}"
    echo "  traversal entries: ${total_count:-0}"
    echo "  with session_id:   ${populated_count:-0}"
    echo ""
    echo -n "Choose [overwrite/keep/abort]: "
    local choice
    read -r choice
    case "$choice" in
      overwrite|o)
        rm -f "$sidecar"
        ;;
      keep|k)
        echo "Keeping existing sidecar. Run 'claude-restore-cmux' (no args) to consume it."
        return 0
        ;;
      *)
        echo "Aborted."
        return 0
        ;;
    esac
  fi

  local tree
  tree=$(cmux --id-format both tree --json --all 2>/dev/null)
  if [ -z "$tree" ]; then
    echo "Failed to read cmux tree."
    return 1
  fi

  # Each surface's session is read from its live process, never inferred from
  # the order in which sessions end: surface -> tty -> the pid on that tty that
  # `claude agents` lists -> that pid's session id.
  local agents_json tty_pids_json claude_ttys_json
  agents_json=$(claude agents --json 2>/dev/null \
    | jq -c '[.[] | select(.kind == "interactive") | {pid, sessionId, cwd}]' 2>/dev/null)
  if [ -z "$agents_json" ]; then
    echo "Failed to read live sessions from 'claude agents --json'."
    return 1
  fi
  tty_pids_json=$(ps -axo pid=,tty= | jq -R -n -c '
    [inputs | [splits(" +")] | map(select(length > 0)) | {pid: (.[0] | tonumber), tty: .[1]}]
  ')
  claude_ttys_json=$(ps -axo tty=,command= | grep '/[c]laude ' | awk '{print $1}' | jq -R -n -c '[inputs]')

  local snapshot_ts selected_ws_name traversal_json total paired_count
  snapshot_ts=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  selected_ws_name=$(jq -r '
    [.windows[].workspaces[] | select(.selected == true) | (.title // "")][0] // ""
  ' <<<"$tree")
  # Walk windows asc -> workspaces asc -> panes asc -> surfaces by index_in_pane.
  # Filter to terminal surfaces — browser surfaces aren't Claude sessions.
  # If invoked from inside cmux, exclude the script's own surface so the
  # close loop doesn't kill the process running it.
  traversal_json=$(jq -c \
    --arg cur_sid "$CMUX_SURFACE_ID" \
    --argjson agents "$agents_json" \
    --argjson tty_pids "$tty_pids_json" \
    --argjson claude_ttys "$claude_ttys_json" '
    [
      .windows | sort_by(.index // 0) | .[] as $win
      | $win.workspaces | sort_by(.index // 0) | .[] as $w
      | $w.panes | sort_by(.index // 0) | .[] as $p
      | $p.surfaces | sort_by(.index_in_pane // .index // 0) | .[] as $s
      | select($s.type == "terminal")
      | select($cur_sid == "" or $s.id != $cur_sid)
      | (($s.tty // "") | sub("^/dev/"; "")) as $tty
      | [$tty_pids[] | select(.tty == $tty) | .pid] as $pids
      | ([$agents[] | select(.pid | IN($pids[]))][0]) as $agent
      | {
          workspace_id: $w.id,
          workspace_name: ($w.title // ""),
          workspace_index: ($w.index // 0),
          workspace_ref: $w.ref,
          pane_index: ($p.index // 0),
          pane_ref: $p.ref,
          surface_index: ($s.index_in_pane // $s.index // 0),
          surface_ref: $s.ref,
          surface_id: $s.id,
          surface_title: ($s.title // ""),
          session_id: ($agent.sessionId // ""),
          pid: ($agent.pid // null),
          agent_cwd: ($agent.cwd // ""),
          claude_on_tty: ($tty | IN($claude_ttys[]))
        }
    ]
  ' <<<"$tree")

  total=$(jq 'length' <<<"$traversal_json")
  paired_count=$(jq '[.[] | select(.session_id != "")] | length' <<<"$traversal_json")
  if [ "$paired_count" -eq 0 ]; then
    echo "No Claude sessions found in cmux."
    return 1
  fi

  echo ""
  if [ -n "$CMUX_SURFACE_ID" ]; then
    echo "Excluded current surface from snapshot: $CMUX_SURFACE_ID"
  fi
  echo "Snapshot at $snapshot_ts ($total surfaces, $paired_count with a Claude session):"
  echo "$traversal_json" | jq -r '
    group_by(.workspace_index) | sort_by(.[0].workspace_index) | .[] |
    "  Workspace [\(.[0].workspace_index)] \(.[0].workspace_ref) \"\(.[0].workspace_name)\" (\(. | length) surfaces)" +
    (map("\n      \(.surface_ref) [pane:\(.pane_index) idx:\(.surface_index)] \(if .session_id == "" then "--------" else .session_id[0:8] end) \"\(.surface_title)\"") | join(""))
  '
  echo ""
  echo "Selected workspace name: \"$selected_ws_name\""
  echo ""

  # A surface with no session is left alone: not closed, not in the sidecar.
  # Those that still have a claude process are called out, because that is a
  # chat the restore will not bring back.
  local unpaired_lines
  unpaired_lines=$(jq -r '
    .[] | select(.session_id == "")
    | "     \(.surface_ref) \"\(.surface_title)\" — " +
      (if .claude_on_tty then "claude is running, but its session was not found" else "not a Claude session" end)
  ' <<<"$traversal_json")
  if [ -n "$unpaired_lines" ]; then
    echo "⚠  No Claude session to save for these surfaces. They stay open and won't be restored:"
    echo "$unpaired_lines"
    echo ""
  fi

  echo -n "Save and close $paired_count Claude session(s)? [y/N]: "
  local confirm
  read -r confirm
  if [[ "$confirm" != [yY] ]]; then
    echo "Cancelled."
    return 0
  fi

  # `claude --resume` only finds a session from its project root, which is the
  # first cwd in its transcript, not wherever the session has cd'd to since
  # (log-session-end.sh applies the same rule).
  local entry sid scwd sbranch sidecar_entries="[]"
  local -a transcripts
  while IFS= read -r entry; do
    sid=$(jq -r '.session_id' <<<"$entry")
    transcripts=("$HOME"/.claude/projects/*/"$sid".jsonl(N))
    scwd=""
    if (( ${#transcripts[@]} > 0 )); then
      scwd=$(jq -rn 'first(inputs | select(.cwd) | .cwd) // ""' "${transcripts[1]}" 2>/dev/null)
    fi
    [ -z "$scwd" ] && scwd=$(jq -r '.agent_cwd' <<<"$entry")
    sbranch=$(git -C "$scwd" branch --show-current 2>/dev/null)
    sidecar_entries=$(jq -c --argjson e "$entry" --arg cwd "$scwd" --arg branch "$sbranch" \
      '. + [$e + {cwd: $cwd, branch: $branch} | del(.pid, .agent_cwd, .claude_on_tty)]' \
      <<<"$sidecar_entries")
  done < <(jq -c '.[] | select(.session_id != "")' <<<"$traversal_json")

  jq -n -c \
    --arg ts "$snapshot_ts" \
    --arg selname "$selected_ws_name" \
    --argjson trav "$sidecar_entries" \
    '{snapshot_ts:$ts, selected_workspace_name:$selname, traversal:$trav}' \
    > "$sidecar_tmp" || { echo "Failed to write sidecar."; return 1; }
  mv "$sidecar_tmp" "$sidecar"
  echo "Sidecar written: $sidecar ($paired_count sessions)"
  echo ""

  # The sidecar is written before anything is closed, so a close that fails or
  # stalls cannot change what gets restored.
  # /exit rather than cmux close-surface: close-surface errors on the last
  # surface in a workspace ("Cannot close the last surface"), and /exit runs the
  # SessionEnd hook that feeds the ad-hoc `claude-restore-cmux N`. Any dead
  # shell left behind goes away when cmux relaunches.
  local idx=0 surf_ref ws_ref stitle
  while IFS= read -r entry; do
    idx=$((idx + 1))
    surf_ref=$(jq -r '.surface_ref' <<<"$entry")
    ws_ref=$(jq -r '.workspace_ref' <<<"$entry")
    stitle=$(jq -r '.surface_title' <<<"$entry")

    echo "[$idx/$paired_count] $ws_ref/$surf_ref \"$stitle\""
    if ! echo "/exit" | "$HOME/.claude/skills/cc-delegate/bin/cc-delegate-send" --no-nonce "$ws_ref" "$surf_ref" >/dev/null; then
      echo "  !! could not send /exit"
    fi
  done < <(jq -c '.[]' <<<"$sidecar_entries")

  # /exit is typed into the tab, so it isn't guaranteed to end the session: for
  # one attached to a background session it only detaches. Report any that are
  # still alive.
  local timeout_secs=30 waited=0 pid
  local -a session_pids still_running
  session_pids=(${(f)"$(jq -r '.[] | select(.session_id != "") | .pid' <<<"$traversal_json")"})
  while :; do
    still_running=()
    for pid in "${session_pids[@]}"; do
      kill -0 "$pid" 2>/dev/null && still_running+=("$pid")
    done
    (( ${#still_running[@]} == 0 || waited >= timeout_secs )) && break
    sleep 1
    waited=$((waited + 1))
  done

  echo ""
  echo "Closed $((paired_count - ${#still_running[@]})) of $paired_count Claude tab(s); all $paired_count are in the sidecar."
  if (( ${#still_running[@]} > 0 )); then
    echo "Still running after ${timeout_secs}s (saved, and will be restored like the rest):"
    for pid in "${still_running[@]}"; do
      jq -r --argjson pid "$pid" \
        '.[] | select(.pid == $pid) | "    \(.surface_ref) \"\(.surface_title)\""' <<<"$traversal_json"
    done
  fi
  echo ""
  echo "Next: quit cmux entirely, relaunch it, then run \`claude-restore-cmux\` (no args)."
}

# Sidecar-driven restore: every traversal entry already has a session_id, so we
# never re-read session-history.jsonl. Multi-pane layouts are flattened (v1).
_claude_restore_cmux_bulk() {
  local sidecar="$HOME/.config/claude-personal/cmux-restore-pending.json"

  if [ ! -f "$sidecar" ]; then
    echo "No sidecar at $sidecar."
    return 1
  fi

  local total missing
  total=$(jq -r '.traversal | length' "$sidecar" 2>/dev/null)
  missing=$(jq -r '[.traversal[] | select((.session_id // "") | length == 0)] | length' "$sidecar" 2>/dev/null)
  if [ -z "$missing" ] || [ -z "$total" ]; then
    echo "Sidecar at $sidecar is malformed."
    return 1
  fi
  if [ "$missing" -gt 0 ]; then
    echo "Sidecar is partial — $missing of $total entries missing session_id."
    echo "Run 'claude-restore-cmux N' (ad-hoc) to recover the closed sessions, then discard the sidecar:"
    echo "  rm $sidecar"
    return 1
  fi

  local groups selected_name num_workspaces
  groups=$(jq -c '
    .traversal
    | group_by(.workspace_name)
    | sort_by(.[0].workspace_index)
    | map({
        workspace_name: .[0].workspace_name,
        workspace_index: .[0].workspace_index,
        sessions: .
      })
  ' "$sidecar")
  selected_name=$(jq -r '.selected_workspace_name // ""' "$sidecar")
  num_workspaces=$(jq 'length' <<<"$groups")

  local run_log_dir="$HOME/Library/Logs/claude-restore-cmux"
  mkdir -p "$run_log_dir"
  local run_log="$run_log_dir/$(date +%Y-%m-%dT%H-%M-%S)-bulk.log"

  {
    echo "Run log: $run_log"
    echo "Source:  $sidecar"
    echo ""
    echo "$groups" | jq -r '
      .[] |
      (if .workspace_name == "" then "(default name)" else .workspace_name end) as $ws |
      "Workspace: \($ws) (\(.sessions | length) sessions)" +
      (.sessions | to_entries | map(
        "\n  \(.key + 1)) \(if (.value.name // "" | length) > 0 then .value.name else .value.session_id end)  \(.value.cwd)  [\(.value.branch // "no branch")]" +
        (if (.value.surface_title // "" | length) > 0 then "  tab=\"\(.value.surface_title)\"" else "" end)
      ) | join("")) + "\n"
    '
  } | tee "$run_log"

  {
    echo "Sidecar JSON (full):"
    jq . "$sidecar"
  } >> "$run_log"

  echo -n "Restore $total sessions across $num_workspaces workspaces from sidecar? [y/N]: "
  local confirm
  read -r confirm
  if [[ "$confirm" != [yY] ]]; then
    echo "Cancelled." | tee -a "$run_log"
    _claude_restore_prune_logs "$run_log_dir"
    return 0
  fi

  {
    local -a rename_queue=()

    while IFS= read -r group; do
      local ws_name first ws_ref target_ws_idx
      ws_name=$(jq -r '.workspace_name' <<<"$group")
      target_ws_idx=$(jq -r '.workspace_index' <<<"$group")
      first=true
      ws_ref=""

      while IFS= read -r session; do
        local sid scwd stitle surf_ref
        sid=$(jq -r 'if (.name // "" | length) > 0 then .name else .session_id end' <<<"$session")
        scwd=$(jq -r '.cwd' <<<"$session")
        stitle=$(jq -r '.surface_title // ""' <<<"$session")

        [ ! -d "$scwd" ] && scwd="$HOME"

        surf_ref=""
        if [ "$first" = true ]; then
          ws_ref=$(cmux new-workspace --cwd "$scwd" --command "claude --resume ${(q)sid}" | awk '{print $2}')
          if [ -z "$ws_ref" ]; then
            echo "  !! new-workspace returned no ws_ref for $sid; skipping rest of group"
            break
          fi

          # Empty workspace_name is a valid value in bulk mode — preserve cmux
          # default rather than substituting "Restored sessions".
          if [ -n "$ws_name" ]; then
            cmux rename-workspace --workspace "$ws_ref" -- "$ws_name" >/dev/null 2>&1
          fi

          # cmux new-workspace prepends; reorder to the snapshot's workspace_index
          # so workspaces end up in their original display order.
          cmux reorder-workspace --workspace "$ws_ref" --index "$target_ws_idx" >/dev/null 2>&1

          surf_ref=$(cmux tree --json 2>/dev/null | jq -r \
            --arg ws "$ws_ref" \
            '.windows[].workspaces[] | select(.ref == $ws) | .panes[].surfaces[].ref' | head -1)
          first=false
        else
          surf_ref=$(cmux new-surface --workspace "$ws_ref" | awk '{print $2}')
          if [ -z "$surf_ref" ]; then
            echo "  !! new-surface returned no surf_ref for $sid; skipping"
            continue
          fi
          # cmux new-surface prepends (places new surface at idx 0), which
          # would reverse our intended order. Reorder to the snapshot's
          # surface_index so the final layout matches the original positions.
          local target_idx
          target_idx=$(jq -r '.surface_index' <<<"$session")
          cmux reorder-surface --workspace "$ws_ref" --surface "$surf_ref" --index "$target_idx" >/dev/null 2>&1
          cmux send --workspace "$ws_ref" --surface "$surf_ref" -- "cd ${(q)scwd} && claude --resume ${(q)sid}"$'\n' >/dev/null 2>&1
        fi

        if [ -n "$stitle" ]; then
          echo "  $ws_ref $surf_ref <- $sid ($scwd)  tab=\"$stitle\""
          rename_queue+=("$ws_ref"$'\x1f'"$surf_ref"$'\x1f'"$stitle")
        else
          echo "  $ws_ref $surf_ref <- $sid ($scwd)"
        fi
      done < <(jq -c '.sessions[]' <<<"$group")
    done < <(jq -c '.[]' <<<"$groups")

    if (( ${#rename_queue[@]} > 0 )); then
      echo ""
      echo "Restoring ${#rename_queue[@]} manually-named tabs..."
      local entry rq_ws rq_surf rq_title
      for entry in "${rename_queue[@]}"; do
        IFS=$'\x1f' read -r rq_ws rq_surf rq_title <<<"$entry"
        if cmux rename-tab --workspace "$rq_ws" --surface "$rq_surf" "$rq_title" >/dev/null 2>&1; then
          echo "  $rq_surf -> \"$rq_title\""
        else
          echo "  !! failed: $rq_surf -> \"$rq_title\""
        fi
      done
    fi

    if [ -n "$selected_name" ]; then
      local target_ref
      target_ref=$(cmux tree --json --all 2>/dev/null | jq -r \
        --arg t "$selected_name" \
        '[.windows[].workspaces[] | select(.title == $t) | .ref] | last // ""')
      if [ -n "$target_ref" ]; then
        cmux select-workspace --workspace "$target_ref" >/dev/null 2>&1
        echo ""
        echo "Selected workspace: $target_ref (\"$selected_name\")"
      else
        echo ""
        echo "note: no workspace matches selected_workspace_name=\"$selected_name\"; leaving cmux default."
      fi
    fi

    echo ""
    echo "Restored $total sessions across $num_workspaces workspaces."
  } 2>&1 | tee -a "$run_log"

  rm -f "$sidecar"
  echo "Sidecar consumed and removed."
  _claude_restore_prune_logs "$run_log_dir"
}
