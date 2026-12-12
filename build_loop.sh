#!/bin/sh
# Builds one recitation cycle (Al-Ikhlas, Al-Falaq, An-Nas) and repeats it
# 10 times into a single pre-encoded loop so the runtime only has to copy it.
set -e
ffmpeg -y -hide_banner -loglevel error \
  -f lavfi -t 1.5 -i anullsrc=r=44100:cl=stereo -i ikhlas.mp3 \
  -f lavfi -t 1.5 -i anullsrc=r=44100:cl=stereo -i s113.mp3 \
  -f lavfi -t 1.5 -i anullsrc=r=44100:cl=stereo -i s114.mp3 \
  -filter_complex "[0:a][1:a][2:a][3:a][4:a][5:a]concat=n=6:v=0:a=1[out]" \
  -map "[out]" -ar 44100 -ac 2 -c:a aac -b:a 96k cycle.m4a

ffmpeg -y -hide_banner -loglevel error \
  -loop 1 -framerate 25 -i frame.png -i cycle.m4a \
  -c:v libx264 -preset medium -tune stillimage -crf 18 \
  -maxrate 1500k -bufsize 3000k -pix_fmt yuv420p -g 50 -profile:v high \
  -c:a copy -shortest cycle.mp4

ffmpeg -y -hide_banner -loglevel error -stream_loop 9 -i cycle.mp4 -c copy loop.mp4
rm -f cycle.m4a cycle.mp4
ls -lh loop.mp4
