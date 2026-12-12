# athar-quran-stream

Docker image for the أثر Quran live stream: a still mushaf page (Madinah mushaf, page 604)
inside a decorative frame, with a CC0 recitation of Al-Ikhlas, Al-Falaq and An-Nas by
Aaqib Azeez (Wikimedia Commons), pre-encoded into a 19-minute loop.

The runtime only copies the pre-encoded stream to YouTube RTMPS, so CPU stays near zero.

- `TARGET=youtube STREAM_KEY=...` pushes to `rtmps://a.rtmps.youtube.com/live2/<key>`.
- `TARGET=test TEST_SECONDS=300` muxes to `/tmp/out.flv` and logs ffmpeg stats (no network).

Image: `ghcr.io/msma839/athar-quran-stream:latest`

Sources: page image from the KFGQPC Madinah mushaf (quran.com image generator family);
recitations CC0 via Wikimedia Commons (Aaqib Azeez).
