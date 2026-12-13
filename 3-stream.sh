#!/bin/sh
# Athar Quran live stream container — plays the baked playlist (ident then surah,
# surahs 078..114 in order) to YouTube over RTMPS.
#   TARGET=youtube  STREAM_KEY=<key>  [LOOPS=5]  -> push to YouTube, stop after 5 cycles
#   TARGET=test     TEST_SECONDS=300             -> write /tmp/out.flv (no network)
#
# The playlist is one public R2 url per line, baked into the image at
# /app/playlist.txt. Every url is checked at startup and an unreachable one is
# skipped and logged. LOOPS=0 streams forever; STREAM_SECONDS, when set, wins over
# LOOPS. Each item start/end, cycle, reconnect and error is one JSON line in
# $LOG_FILE (default /tmp/athar-stream.jsonl) and on stdout.
set -e

PLAYLIST="${PLAYLIST:-/app/playlist.txt}"
LIST="${LIST_FILE:-/tmp/playlist.list}"
PLAN="${PLAN_FILE:-/tmp/playlist.plan}"
LOG_FILE="${LOG_FILE:-/tmp/athar-stream.jsonl}"
FF_LOG="${FFMPEG_LOG:-/tmp/ffmpeg.log}"
PROGRESS="${PROGRESS_FILE:-/tmp/ffmpeg-progress.log}"
RECONNECT_DELAY="${RECONNECT_DELAY:-10}"
SECS="${STREAM_SECONDS:-0}"
LOOPS="${LOOPS:-5}"

# ---- structured log: one JSON object per line, to stdout and to $LOG_FILE ----
log_event() {
  _ev="$1"; shift
  _line="{\"ts\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\",\"event\":\"$_ev\""
  for _kv in "$@"; do
    _k=${_kv%%=*}; _v=${_kv#*=}
    _line="$_line,\"$_k\":\"$_v\""
  done
  _line="$_line}"
  printf '%s\n' "$_line" >> "$LOG_FILE"
  printf '%s\n' "$_line"
}

# Length of a remote object in microseconds, 0 when it cannot be read.
duration_us() {
  _d=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$1" 2>/dev/null) || _d=""
  case "$_d" in ''|*[!0-9.]*) echo 0; return 0;; esac
  awk -v d="$_d" 'BEGIN{printf "%d", d*1000000}'
}

# Reads the baked playlist and writes the ffmpeg list plus the timing plan
# (index|start_us|end_us|kind|surah|url).
build_plan() {
  if [ ! -f "$PLAYLIST" ]; then
    log_event error "message=playlist_missing" "path=$PLAYLIST"
    exit 1
  fi
  : > "$LIST"
  : > "$PLAN"
  total=0; idx=0; skipped=0
  while IFS= read -r url; do
    case "$url" in ''|'#'*) continue;; esac
    us=$(duration_us "$url")
    if [ "$us" -le 0 ]; then
      skipped=$((skipped + 1))
      log_event error "message=url_unreachable" "url=$url"
      continue
    fi
    name=${url##*/}
    surah=$(echo "$name" | sed 's/^athar-juz-amma-//; s/^fasel-//; s/\.mp4$//')
    case "$name" in *-fasel-*) kind=fasel;; *) kind=surah;; esac
    printf "file '%s'\n" "$url" >> "$LIST"
    idx=$((idx + 1))
    printf "%s|%s|%s|%s|%s|%s\n" "$idx" "$total" "$((total + us))" "$kind" "$surah" "$url" >> "$PLAN"
    total=$((total + us))
  done < "$PLAYLIST"
  TOTAL=$idx
  CYCLE_US=$total
  if [ "$TOTAL" -eq 0 ]; then
    log_event error "message=playlist_empty"
    exit 1
  fi
  log_event playlist_ready "source=$PLAYLIST" "items=$TOTAL" "skipped=$skipped" \
    "cycle_seconds=$((CYCLE_US / 1000000))"
}

# Latest output timestamp ffmpeg reported, in microseconds.
progress_us() {
  [ -f "$PROGRESS" ] || { echo 0; return 0; }
  awk -F= '/^out_time_us=/{v=$2} END{ if (v=="" || v=="N/A") print 0; else print v }' "$PROGRESS" 2>/dev/null || echo 0
}

# Walks the plan against ffmpeg's own progress: logs every item start/end, each
# completed cycle, and the loop number.
monitor_items() {
  _last=0; _cycle=-1
  while :; do
    _us=$(progress_us)
    if [ "$_us" -gt 0 ] && [ "$CYCLE_US" -gt 0 ]; then
      _cyc=$((_us / CYCLE_US))
      _pos=$((_us - _cyc * CYCLE_US))
      _found=""
      while IFS='|' read -r _idx _start _end _kind _surah _url; do
        if [ "$_pos" -ge "$_start" ] && [ "$_pos" -lt "$_end" ]; then
          _found="$_idx|$_kind|$_surah"
          break
        fi
      done < "$PLAN"
      if [ -n "$_found" ]; then
        _idx=${_found%%|*}; _rest=${_found#*|}; _kind=${_rest%%|*}; _surah=${_rest#*|}
        if [ "$_idx" != "$_last" ] || [ "$_cyc" != "$_cycle" ]; then
          if [ "$_last" != "0" ]; then
            log_event item_end "loop=$((_cycle + 1))" "index=$_last"
          fi
          if [ "$_cycle" -ge 0 ] && [ "$_cyc" != "$_cycle" ]; then
            log_event cycle_end "loop=$((_cycle + 1))"
            log_event cycle_start "loop=$((_cyc + 1))"
          fi
          log_event item_start "loop=$((_cyc + 1))" "index=$_idx" "kind=$_kind" \
            "surah=$_surah" "offset_seconds=$((_pos / 1000000))"
          _last=$_idx; _cycle=$_cyc
        fi
      fi
    fi
    sleep 1
  done
}

# $1 = extra args (may be empty), $2 = output url
run_ffmpeg() {
  : > "$PROGRESS"
  ffmpeg -hide_banner -nostdin -loglevel info -stats -progress "$PROGRESS" \
    -re -protocol_whitelist file,http,https,tcp,tls,crypto \
    -f concat -safe 0 -stream_loop -1 -i "$LIST" $1 \
    -map 0:v:0 -map 0:a:0 -sn -dn -c copy \
    -f flv -flvflags no_duration_filesize "$2" >> "$FF_LOG" 2>&1 &
  _ff=$!
  tail -n +1 -f "$FF_LOG" 2>/dev/null &
  _tail=$!
  monitor_items &
  _mon=$!
  _rc=0
  wait "$_ff" || _rc=$?
  kill "$_mon" "$_tail" 2>/dev/null || true
  wait "$_mon" 2>/dev/null || true
  return "$_rc"
}

last_error() {
  tr '\r' '\n' < "$FF_LOG" 2>/dev/null \
    | grep -i -m1 -E 'error|failed|invalid|refused|denied' \
    | tr -d '"\\' | cut -c1-180
}

build_plan

MAX_LOOPS=""
RUN_SECONDS=""
if [ -n "$SECS" ] && [ "$SECS" != "0" ]; then
  RUN_SECONDS="$SECS"
elif [ -n "$LOOPS" ] && [ "$LOOPS" != "0" ]; then
  MAX_LOOPS="$LOOPS"
  RUN_SECONDS=$(awk -v c="$CYCLE_US" -v n="$LOOPS" 'BEGIN{printf "%d", (c * n) / 1000000}')
  log_event plan_loops "loops=$LOOPS" "cycle_seconds=$((CYCLE_US / 1000000))" "total_seconds=$RUN_SECONDS"
fi

if [ "$TARGET" = "youtube" ]; then
  if [ -z "$STREAM_KEY" ]; then
    log_event error "message=stream_key_empty"
    exit 1
  fi
  if [ -n "$RUN_SECONDS" ]; then
    log_event run_start "mode=bounded" "seconds=$RUN_SECONDS" "loops=$LOOPS" "target=youtube"
    _rc=0
    run_ffmpeg "-t $RUN_SECONDS" "rtmps://a.rtmps.youtube.com/live2/${STREAM_KEY}" || _rc=$?
    log_event run_end "code=$_rc" "seconds=$RUN_SECONDS" "last_error=$(last_error)"
    exit 0
  fi
  _loop=0
  while true; do
    _loop=$((_loop + 1))
    log_event run_start "mode=forever" "attempt=$_loop" "target=youtube"
    _rc=0
    run_ffmpeg "" "rtmps://a.rtmps.youtube.com/live2/${STREAM_KEY}" || _rc=$?
    log_event ffmpeg_exit "attempt=$_loop" "code=$_rc" "last_error=$(last_error)"
    log_event reconnect "attempt=$_loop" "delay_seconds=$RECONNECT_DELAY"
    sleep "$RECONNECT_DELAY"
  done
fi

log_event run_start "mode=test" "seconds=${TEST_SECONDS:-300}" "target=test"
_rc=0
run_ffmpeg "-t ${TEST_SECONDS:-300}" "/tmp/out.flv" || _rc=$?
log_event run_end "code=$_rc" "last_error=$(last_error)"
