#!/bin/sh
# Builds one recitation cycle: Surah An-Naba (4:31) then Surah Al-Ikhlas (0:14),
# re-encoded once so the runtime can push it with -c copy.
set -e
printf "file 'naba.mp4'\nfile 'ikhlas.mp4'\n" > list.txt
ffmpeg -y -hide_banner -loglevel error -f concat -safe 0 -i list.txt \
  -c:v libx264 -preset veryfast -crf 20 -maxrate 1500k -bufsize 3000k \
  -g 60 -keyint_min 60 -sc_threshold 0 -pix_fmt yuv420p -profile:v high -r 30 \
  -c:a aac -b:a 128k -ar 48000 -ac 2 loop.mp4
rm -f list.txt
ls -lh loop.mp4
