#!/bin/sh
# Athar Quran stream container.
#   TARGET=youtube  STREAM_KEY=<key>  [STREAM_SECONDS=7200]  -> push to YouTube RTMPS
#   TARGET=test     TEST_SECONDS=300                         -> write to /tmp/out.flv
set -e
LOOP=/app/loop.mp4
SECS="${STREAM_SECONDS:-7200}"

if [ "$TARGET" = "youtube" ]; then
  if [ -z "$STREAM_KEY" ]; then
    echo "TARGET=youtube but STREAM_KEY is empty" >&2
    exit 1
  fi
  echo "starting YouTube RTMPS stream for ${SECS}s (copy mode, no re-encode)"
  exec ffmpeg -hide_banner -nostdin -loglevel info -stats \
    -re -stream_loop -1 -i "$LOOP" -t "$SECS" -c copy \
    -f flv -flvflags no_duration_filesize \
    "rtmps://a.rtmps.youtube.com/live2/${STREAM_KEY}"
fi

echo "test mode: muxing ${TEST_SECONDS}s to /tmp/out.flv (no network)"
exec ffmpeg -hide_banner -nostdin -loglevel info -stats \
  -re -stream_loop -1 -i "$LOOP" -c copy -t "$TEST_SECONDS" \
  -f flv /tmp/out.flv
