#!/bin/sh
# Athar Quran live stream container — full Juz' Amma (surahs 078..114) in order.
#   TARGET=youtube  STREAM_KEY=<key>  [STREAM_SECONDS=0]  -> push to YouTube RTMPS
#   TARGET=test     TEST_SECONDS=300                       -> write /tmp/out.flv (no network)
#
# The masters are read from public R2 over https at runtime, so the image carries
# no media. STREAM_SECONDS empty or 0 means "no -t at all": stream forever.
set -e

FIRST_SURAH="${FIRST_SURAH:-78}"
LAST_SURAH="${LAST_SURAH:-114}"
BASE="${R2_PUBLIC_BASE:-https://pub-262c19b1ff51461c93deaf719339cc86.r2.dev}"
# Per-surah ident ("فاصل") played right before each surah. Set FASEL_TEMPLATE=off
# to stream the surahs only. A missing ident is skipped with a warning, so a
# naming mismatch degrades the stream instead of stopping it.
FASEL_TEMPLATE="${FASEL_TEMPLATE:-athar-juz-amma-fasel-%03d.mp4}"
LIST="${PLAYLIST:-/tmp/playlist.txt}"
RECONNECT_DELAY="${RECONNECT_DELAY:-10}"
SECS="${STREAM_SECONDS:-0}"

# True when the object is readable (public R2 over https).
remote_ok() {
  ffprobe -v error -show_entries format=duration -of csv=p=0 "$1" >/dev/null 2>&1
}

build_playlist() {
  : > "$LIST"
  idents=0
  missing=""
  n="$FIRST_SURAH"
  while [ "$n" -le "$LAST_SURAH" ]; do
    surah_url=$(printf "%s/athar-juz-amma-%03d.mp4" "$BASE" "$n")
    if [ -n "$FASEL_TEMPLATE" ] && [ "$FASEL_TEMPLATE" != "off" ]; then
      fasel_url=$(printf "%s/$FASEL_TEMPLATE" "$BASE" "$n")
      if remote_ok "$fasel_url"; then
        printf "file '%s'\n" "$fasel_url" >> "$LIST"
        idents=$((idents + 1))
      else
        missing="$missing $(printf '%03d' "$n")"
      fi
    fi
    printf "file '%s'\n" "$surah_url" >> "$LIST"
    n=$((n + 1))
  done
  echo "playlist: $((LAST_SURAH - FIRST_SURAH + 1)) surahs, $idents idents from $BASE"
  [ -n "$missing" ] && echo "warning: no ident for surahs:$missing (streaming those surahs without one)" >&2
}

# -re realtime pacing; the concat demuxer needs https whitelisted to read R2;
# -stream_loop -1 loops the whole playlist; -map/-sn/-dn keep video+audio only
# (the masters also carry a mov_text subtitle track that FLV cannot mux).
run_stream() {
  ffmpeg -hide_banner -nostdin -loglevel info -stats \
    -re -protocol_whitelist file,http,https,tcp,tls,crypto \
    -f concat -safe 0 -stream_loop -1 -i "$LIST" $1 \
    -map 0:v:0 -map 0:a:0 -sn -dn -c copy \
    -f flv -flvflags no_duration_filesize \
    "rtmps://a.rtmps.youtube.com/live2/${STREAM_KEY}"
}

run_test() {
  echo "test mode: muxing ${TEST_SECONDS:-300}s to /tmp/out.flv (no network)"
  ffmpeg -hide_banner -nostdin -loglevel info -stats \
    -re -protocol_whitelist file,http,https,tcp,tls,crypto \
    -f concat -safe 0 -stream_loop -1 -i "$LIST" -t "${TEST_SECONDS:-300}" \
    -map 0:v:0 -map 0:a:0 -sn -dn -c copy \
    -f flv /tmp/out.flv
}

build_playlist

if [ "$TARGET" = "youtube" ]; then
  if [ -z "$STREAM_KEY" ]; then
    echo "TARGET=youtube but STREAM_KEY is empty" >&2
    exit 1
  fi
  if [ -n "$SECS" ] && [ "$SECS" != "0" ]; then
    echo "bounded run: ${SECS}s"
    run_stream "-t $SECS"
    exit 0
  fi
  while true; do
    echo "streaming Juz Amma ${FIRST_SURAH}-${LAST_SURAH} to YouTube (copy mode, loop forever)"
    rc=0
    run_stream "" || rc=$?
    echo "ffmpeg exited with $rc; reconnecting in ${RECONNECT_DELAY}s" >&2
    sleep "$RECONNECT_DELAY"
  done
fi

run_test
