# ---- runtime ----
# No media in the image: the surah masters are read from public R2 at runtime.
FROM alpine:3.20
RUN apk add --no-cache ffmpeg ca-certificates
WORKDIR /app
COPY stream.sh /app/stream.sh
RUN chmod +x /app/stream.sh
ENV TARGET=test \
    STREAM_KEY="" \
    STREAM_SECONDS=0 \
    TEST_SECONDS=300
ENTRYPOINT ["/app/stream.sh"]
