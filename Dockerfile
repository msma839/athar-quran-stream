# ---- stage 1: build the pre-encoded loop video ----
FROM alpine:3.20 AS media
RUN apk add --no-cache ffmpeg
WORKDIR /asset
COPY naba.mp4 ikhlas.mp4 ./
COPY build_loop.sh ./
RUN sh build_loop.sh

# ---- stage 2: runtime ----
FROM alpine:3.20
RUN apk add --no-cache ffmpeg ca-certificates
WORKDIR /app
COPY --from=media /asset/loop.mp4 /app/loop.mp4
COPY stream.sh /app/stream.sh
RUN chmod +x /app/stream.sh
ENV TARGET=test \
    STREAM_KEY="" \
    STREAM_SECONDS=7200 \
    TEST_SECONDS=300
ENTRYPOINT ["/app/stream.sh"]
