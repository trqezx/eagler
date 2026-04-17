#!/bin/bash

# ─────────────────────────────────────────────
#  Configuration
# ─────────────────────────────────────────────
BASE="$(cd "$(dirname "$0")" && pwd)"
LOG="$BASE/stop.log"

declare -A STOP_CMDS=(
  [server]="stop"
  [velocity]="shutdown"
  [limbo]="stop"
  [playit]="q"
)

SESSIONS=("limbo" "server" "velocity")
MAX_WAIT=90

# ─────────────────────────────────────────────
#  Helpers
# ─────────────────────────────────────────────
log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG"; }

parse_time() {
  local input="${1//-/ }"
  local total=0

  if [[ "$input" =~ ^([0-9]{1,2}):([0-9]{2})$ ]]; then
    local th="${BASH_REMATCH[1]}" tm="${BASH_REMATCH[2]}"
    local now=$(( $(date +%H)*3600 + $(date +%M)*60 + $(date +%S) ))
    local target=$(( th*3600 + tm*60 ))
    local diff=$(( target - now ))
    (( diff <= 0 )) && diff=$(( diff + 86400 ))
    echo "$diff"; return
  fi

  if [[ "$input" =~ ^([0-9]+)\.([0-9]+)[hH]$ ]]; then
    local whole="${BASH_REMATCH[1]}"
    local frac="${BASH_REMATCH[2]:0:2}"
    (( ${#frac} == 1 )) && frac="${frac}0"
    echo $(( whole*3600 + frac*36 )); return
  fi

  [[ "$input" =~ ([0-9]+)[[:space:]]*[hH] ]] && total=$(( total + BASH_REMATCH[1]*3600 ))
  [[ "$input" =~ ([0-9]+)[[:space:]]*[mM] ]] && total=$(( total + BASH_REMATCH[1]*60  ))
  echo "$total"
}

fmt_duration() {
  local s=$1
  local h=$(( s/3600 )) m=$(( (s%3600)/60 )) sec=$(( s%60 ))
  (( h > 0 ))   && printf "%dh " $h
  (( m > 0 ))   && printf "%dm " $m
  (( sec > 0 )) && printf "%ds"  $sec
  echo
}

session_has_running_process() {
  local session="$1"
  local pane_pid
  pane_pid=$(tmux display-message -t "$session" -p "#{pane_pid}" 2>/dev/null) || return 1
  [[ -z "$pane_pid" ]] && return 1
  pgrep -P "$pane_pid" > /dev/null 2>&1
}

stop_all() {
  local any_failed=0

  # Build session list — include playit only if it's running
  local sessions_to_stop=("${SESSIONS[@]}")
  tmux has-session -t playit 2>/dev/null && sessions_to_stop+=("playit")

  for session in "${sessions_to_stop[@]}"; do
    if ! tmux has-session -t "$session" 2>/dev/null; then
      echo "  [$session] Session not found — skipping."
      continue
    fi
    local cmd="${STOP_CMDS[$session]}"
    echo "  [$session] Sending: '$cmd'"
    tmux send-keys -t "$session" "$cmd" Enter
    if [[ "$session" == "playit" ]]; then
      sleep 0.5
      tmux send-keys -t "$session" "y" Enter
    fi

    local waited=0
    while session_has_running_process "$session"; do
      sleep 3; (( waited += 3 ))
      if (( waited >= MAX_WAIT )); then
        echo "  [$session] Timed out — force-killing."
        tmux send-keys -t "$session" C-c
        sleep 2; any_failed=1; break
      fi
    done
    tmux kill-session -t "$session" 2>/dev/null
    echo "  [$session] Done."
  done
  return $any_failed
}

do_shutdown() {
  log "Killing tunnel processes."
  sleep 0.5
  kill -9 $(pgrep -f "code tunnel") 2>/dev/null
}

do_backup() {
  local dest="$BASE/backup"
  local filename="world_$(date '+%Y%m%d_%H%M%S').zip"
  mkdir -p "$dest"
  echo "  Backing up world files..."
  ( cd "$BASE/server" && zip -r "$dest/$filename" world world_nether world_the_end )
  local exit_code=$?
  if (( exit_code == 0 )); then
    log "Backup saved to $dest/$filename"
    echo "  Backup complete: $dest/$filename"
  else
    log "Backup failed (exit $exit_code)."
    echo "  Backup failed."
  fi
}

do_sync() {
  local RATON_UUID="a9605132-b09a-3f92-9298-62339d1e8f40"
  local H5ATI_UUID="cffdbfd7-3699-30c0-94ee-300f516fb315"
  local PLAYERDATA="$BASE/server/world/playerdata"
  local STATS="$BASE/server/world/stats"
  local ADVANCEMENTS="$BASE/server/world/advancements"

  local RATON_FILE="$PLAYERDATA/$RATON_UUID.dat"
  local H5ATI_FILE="$PLAYERDATA/$H5ATI_UUID.dat"

  if [ ! -f "$RATON_FILE" ] && [ ! -f "$H5ATI_FILE" ]; then
    echo "  [sync] Neither playerdata file found — skipping."
    return
  fi

  local NEWER
  if [ ! -f "$RATON_FILE" ]; then
    NEWER="h5a_ti"
  elif [ ! -f "$H5ATI_FILE" ]; then
    NEWER="raton"
  else
    local RATON_TIME H5ATI_TIME
    RATON_TIME=$(stat -c %Y "$RATON_FILE")
    H5ATI_TIME=$(stat -c %Y "$H5ATI_FILE")
    if [ "$RATON_TIME" -gt "$H5ATI_TIME" ]; then
      NEWER="raton"
    else
      NEWER="h5a_ti"
    fi
  fi

  local SRC DST
  if [ "$NEWER" = "raton" ]; then
    SRC="$RATON_UUID"; DST="$H5ATI_UUID"
  else
    SRC="$H5ATI_UUID"; DST="$RATON_UUID"
  fi

  echo "  [sync] Last played as: $NEWER — syncing to other..."

  [ -f "$PLAYERDATA/$SRC.dat"    ] && cp "$PLAYERDATA/$SRC.dat"    "$PLAYERDATA/$DST.dat"    && echo "  [sync] playerdata OK"
  [ -f "$STATS/$SRC.json"        ] && cp "$STATS/$SRC.json"        "$STATS/$DST.json"        && echo "  [sync] stats OK"
  [ -f "$ADVANCEMENTS/$SRC.json" ] && cp "$ADVANCEMENTS/$SRC.json" "$ADVANCEMENTS/$DST.json" && echo "  [sync] advancements OK"

  log "Player sync complete ($NEWER -> other)."
  echo "  [sync] Done."
}

do_playit() {
  if tmux has-session -t playit 2>/dev/null; then
    echo "  [playit] Already running — skipping."
    return
  fi
  tmux new-session -d -s playit -x 220 -y 50
  tmux send-keys -t playit "$BASE/start_playit.sh" Enter
  echo "  [playit] Started. Attach with: tmux attach -t playit"
  log "playit started."
}

# ─────────────────────────────────────────────
#  Upfront questions
# ─────────────────────────────────────────────
YELLOW='\033[1;33m'
RESET='\033[0m'

if [[ -z "$TMUX" ]]; then
  echo -e "${YELLOW}Warning: This script must be run inside a tmux session.${RESET}"
  exit 1
fi

echo ""
echo "  ┌─────────────────────────────────────────┐"
echo "  │        Server Stop Scheduler            │"
echo "  └─────────────────────────────────────────┘"
echo ""
echo "  Time formats: 16:00  |  2h  |  45m  |  1.5h  |  2h-30m  |  0 / n (immediate)"
echo ""

WAIT_SECS=-1
while (( WAIT_SECS < 0 )); do
  read -rp "  Stop servers in: [default: 8h] " RAW_WAIT
  RAW_WAIT="${RAW_WAIT:-8h}"

  if [[ "$RAW_WAIT" =~ ^(0|[Nn]([Oo]?)?)$ ]]; then
    WAIT_SECS=0
  else
    WAIT_SECS=$(parse_time "$RAW_WAIT")
    if (( WAIT_SECS <= 0 )); then
      echo "  X  Could not parse '${RAW_WAIT}' — try again."
      WAIT_SECS=-1
    fi
  fi
done

read -rp "  Shutdown machine after stopping servers? (Y/n) [default: y] " RAW_SHUTDOWN
RAW_SHUTDOWN="${RAW_SHUTDOWN:-y}"
[[ "$RAW_SHUTDOWN" =~ ^[Yy]$ ]] && SHUTDOWN_ENABLED=true || SHUTDOWN_ENABLED=false

read -rp "  Backup worlds after stopping servers? (Y/n) [default: y] " RAW_BACKUP
RAW_BACKUP="${RAW_BACKUP:-y}"
[[ "$RAW_BACKUP" =~ ^[Yy]$ ]] && BACKUP_ENABLED=true || BACKUP_ENABLED=false

read -rp "  Sync raton <> h5a_ti playerdata? (Y/n) [default: y] " RAW_SYNC
RAW_SYNC="${RAW_SYNC:-y}"
[[ "$RAW_SYNC" =~ ^[Yy]$ ]] && SYNC_ENABLED=true || SYNC_ENABLED=false

read -rp "  Start playit (real client)? (y/N) [default: n] " RAW_PLAYIT
RAW_PLAYIT="${RAW_PLAYIT:-n}"
if [[ "$RAW_PLAYIT" =~ ^[Yy]$ ]]; then
  do_playit
fi

echo ""
if (( WAIT_SECS == 0 )); then
  echo "  Stopping servers immediately."
else
  echo "  Stopping servers in: $(fmt_duration $WAIT_SECS)  (at $(TZ="America/Chicago" date -d "+${WAIT_SECS} seconds" '+%H:%M:%S %Z' 2>/dev/null || TZ="America/Chicago" date -v+${WAIT_SECS}S '+%H:%M:%S %Z' 2>/dev/null))"
fi
echo "  Shutdown after:      $( $SHUTDOWN_ENABLED && echo 'yes' || echo 'no' )"
echo "  Backup after:        $( $BACKUP_ENABLED && echo 'yes' || echo 'no' )"
echo "  Sync raton<>h5a_ti:  $( $SYNC_ENABLED && echo 'yes' || echo 'no' )"
echo "  Playit running:      $(tmux has-session -t playit 2>/dev/null && echo 'yes' || echo 'no')"
echo ""

# ─────────────────────────────────────────────
#  Immediate path
# ─────────────────────────────────────────────
if (( WAIT_SECS == 0 )); then
  stop_all
  $SYNC_ENABLED   && do_sync
  $BACKUP_ENABLED && do_backup
  log "Stopped. Shutdown: $( $SHUTDOWN_ENABLED && echo 'yes' || echo 'no' )"
  $SHUTDOWN_ENABLED && do_shutdown
  exit 0
fi

# ─────────────────────────────────────────────
#  Scheduled path
# ─────────────────────────────────────────────
TRIGGER_FILE=$(mktemp /tmp/stop_trigger.XXXXXX)
SLEEP_PID=""
_TIMER_FIRED=false

CURRENT_PANE=$(tmux display-message -p "#{pane_id}" 2>/dev/null)

trap '_TIMER_FIRED=true; [[ -n "$CURRENT_PANE" ]] && tmux send-keys -t "$CURRENT_PANE" "" Enter' USR1

start_timer() {
  local secs=$1
  ( sleep "$secs" && echo "elapsed" > "$TRIGGER_FILE" && kill -USR1 $$ ) &
  SLEEP_PID=$!
}

start_timer "$WAIT_SECS"

echo "  Type 'help' for available commands."
echo "  Server setup complete."
echo ""

# ─────────────────────────────────────────────
#  Interactive shell
# ─────────────────────────────────────────────
cleanup() {
  kill "$SLEEP_PID" 2>/dev/null
  rm -f "$TRIGGER_FILE"
}
trap 'cleanup; echo ""; echo "  Interrupted — exiting."; exit 0' INT TERM

shell_loop() {
  while true; do
    if $_TIMER_FIRED; then
      echo ""
      echo "  Timer elapsed."
      return 0
    fi

    read -rep "> " LINE
    local read_exit=$?

    (( read_exit != 0 )) && { echo ""; return 0; }

    [[ -n "$LINE" ]] && history -s "$LINE"

    if $_TIMER_FIRED; then
      echo ""
      echo "  Timer elapsed."
      return 0
    fi

    case "$LINE" in

      stop)
        read -rp "  Stop servers now? (Y/n) [y] " C; C="${C:-y}"
        if [[ "$C" =~ ^[Yy]$ ]]; then
          kill "$SLEEP_PID" 2>/dev/null
          echo "stop" > "$TRIGGER_FILE"
          return 0
        else
          echo "  Cancelled."
        fi
        ;;

      shutdown)
        read -rp "  Stop servers and shut down NOW? (Y/n) [y] " C; C="${C:-y}"
        if [[ "$C" =~ ^[Yy]$ ]]; then
          kill "$SLEEP_PID" 2>/dev/null
          echo "immediate" > "$TRIGGER_FILE"
          return 0
        else
          echo "  Cancelled."
        fi
        ;;

      "shutdown disable")
        if $SHUTDOWN_ENABLED; then
          SHUTDOWN_ENABLED=false
          echo "  Shutdown after stop: disabled."
        else
          echo "  Shutdown was already disabled."
        fi
        ;;

      "shutdown enable")
        SHUTDOWN_ENABLED=true
        echo "  Shutdown after stop: enabled."
        ;;

      "backup disable")
        if $BACKUP_ENABLED; then
          BACKUP_ENABLED=false
          echo "  Backup after stop: disabled."
        else
          echo "  Backup was already disabled."
        fi
        ;;

      "backup enable")
        BACKUP_ENABLED=true
        echo "  Backup after stop: enabled."
        ;;

      "sync disable")
        if $SYNC_ENABLED; then
          SYNC_ENABLED=false
          echo "  Sync raton<>h5a_ti: disabled."
        else
          echo "  Sync was already disabled."
        fi
        ;;

      "sync enable")
        SYNC_ENABLED=true
        echo "  Sync raton<>h5a_ti: enabled."
        ;;

      "playit start")
        do_playit
        ;;

      "playit stop")
        if tmux has-session -t playit 2>/dev/null; then
          tmux send-keys -t playit "q" Enter
          sleep 0.5
          tmux send-keys -t playit "y" Enter
          sleep 1
          tmux kill-session -t playit 2>/dev/null
          echo "  [playit] Stopped."
          log "playit stopped manually."
        else
          echo "  [playit] Not running."
        fi
        ;;

      timer\ *)
        local arg="${LINE#timer }"
        local parsed
        parsed=$(parse_time "$arg")
        if (( parsed > 0 )); then
          kill "$SLEEP_PID" 2>/dev/null
          _TIMER_FIRED=false
          WAIT_SECS=$parsed
          START_TS=$(date +%s)
          start_timer "$parsed"
          local eta
          eta=$(TZ="America/Chicago" date -d "+${parsed} seconds" '+%H:%M:%S %Z' 2>/dev/null \
             || TZ="America/Chicago" date -v+${parsed}S '+%H:%M:%S %Z' 2>/dev/null)
          echo "  Timer updated — stopping in $(fmt_duration $parsed)  (at ${eta})."
        else
          echo "  Could not parse '${arg}'. Try: timer 2h  |  timer 45m  |  timer 16:00  |  timer 1.5h"
        fi
        ;;

      shutdown\ *)
        local arg="${LINE#shutdown }"
        local parsed
        parsed=$(parse_time "$arg")
        if (( parsed > 0 )); then
          kill "$SLEEP_PID" 2>/dev/null
          _TIMER_FIRED=false
          WAIT_SECS=$parsed
          START_TS=$(date +%s)
          start_timer "$parsed"
          local eta
          eta=$(TZ="America/Chicago" date -d "+${parsed} seconds" '+%H:%M:%S %Z' 2>/dev/null \
             || TZ="America/Chicago" date -v+${parsed}S '+%H:%M:%S %Z' 2>/dev/null)
          echo "  Timer updated — stopping in $(fmt_duration $parsed)  (at ${eta})."
        else
          echo "  Could not parse '${arg}' — ignored."
        fi
        ;;

      status)
        if $_TIMER_FIRED; then
          echo "  Timer: already elapsed — stopping servers momentarily."
        elif kill -0 "$SLEEP_PID" 2>/dev/null; then
          local left=$(( WAIT_SECS - ( $(date +%s) - START_TS ) ))
          (( left < 0 )) && left=0
          local fire_at
          fire_at=$(TZ="America/Chicago" date -d "+${left} seconds" '+%H:%M:%S %Z' 2>/dev/null \
                 || TZ="America/Chicago" date -v+${left}S '+%H:%M:%S %Z' 2>/dev/null \
                 || date -d "+${left} seconds" '+%H:%M:%S' 2>/dev/null)
          echo "  Time until stop    : $(fmt_duration $left)  (at ${fire_at})"
        else
          echo "  Timer: not running."
        fi
        echo "  Shutdown after     : $( $SHUTDOWN_ENABLED && echo 'yes' || echo 'no' )"
        echo "  Backup after       : $( $BACKUP_ENABLED && echo 'yes' || echo 'no' )"
        echo "  Sync raton<>h5a_ti : $( $SYNC_ENABLED && echo 'yes' || echo 'no' )"
        echo "  Playit running     : $(tmux has-session -t playit 2>/dev/null && echo 'yes' || echo 'no')"
        ;;

      help)
        cat <<'HELP'
  Commands:
    stop                 - stop servers now, skip shutdown
    shutdown             - stop servers + shut down machine now
    shutdown disable     - disable shutdown after scheduled stop
    shutdown enable      - re-enable shutdown after scheduled stop
    backup disable       - disable backup after scheduled stop
    backup enable        - re-enable backup after scheduled stop
    sync disable         - disable raton<>h5a_ti sync after scheduled stop
    sync enable          - re-enable raton<>h5a_ti sync after scheduled stop
    playit start         - start playit now
    playit stop          - stop playit now
    timer <time>         - change the stop timer (e.g. timer 2h, timer 45m, timer 16:00, timer 1.5h)
    status               - show time remaining and all settings
    help                 - this message
HELP
        ;;

      "") ;;

      *)
        echo "  Unknown command '${LINE}'. Type 'help' for options."
        ;;
    esac
  done
}

START_TS=$(date +%s)
shell_loop

# ─────────────────────────────────────────────
#  Act on trigger
# ─────────────────────────────────────────────
TRIGGER_VAL=""
[[ -s "$TRIGGER_FILE" ]] && TRIGGER_VAL=$(cat "$TRIGGER_FILE")
rm -f "$TRIGGER_FILE"

case "$TRIGGER_VAL" in
  stop)
    echo "  Stopping servers (no shutdown)..."
    stop_all
    $SYNC_ENABLED   && do_sync
    $BACKUP_ENABLED && do_backup
    log "Stopped via 'stop' command. No shutdown."
    ;;

  immediate)
    echo "  Stopping servers then shutting down..."
    stop_all
    $SYNC_ENABLED   && do_sync
    $BACKUP_ENABLED && do_backup
    log "Stopped via 'shutdown' command."
    do_shutdown
    ;;

  elapsed)
    echo "  Timer elapsed — stopping servers..."
    if stop_all; then
      log "Servers stopped."
      $SYNC_ENABLED   && do_sync
      $BACKUP_ENABLED && do_backup
      if $SHUTDOWN_ENABLED; then
        do_shutdown
      else
        log "Shutdown skipped."
      fi
    else
      log "stop_all reported errors — sync/backup/shutdown aborted."
    fi
    ;;

  *)
    log "Unexpected trigger value '${TRIGGER_VAL}' — no action taken."
    ;;
esac