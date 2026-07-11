#!/usr/bin/env bats
#
# End-to-end tests: drive the real focusradio binary against hermetic local
# resources (no network). Slower than the unit tests (they spawn mpv); run
# with:  bats test/e2e.bats
#
# Requires ffmpeg, python3, mpv, socat, jq, curl. Missing any → skipped.

load e2e_helper

setup() {
    for t in ffmpeg python3 mpv socat jq curl; do
        command -v "$t" >/dev/null || skip "needs $t"
    done
    FR="$BATS_TEST_DIRNAME/../focusradio"
    # A SHORT runtime dir: the mpv IPC socket path must stay under the AF_UNIX
    # ~108-char limit, and BATS_TEST_TMPDIR can be long.
    E2E_RUN="$(mktemp -d /tmp/fr.XXXXXX)"
    export XDG_RUNTIME_DIR="$E2E_RUN"
    export XDG_DATA_HOME="$E2E_RUN/data"
    mkdir -p "$XDG_DATA_HOME"
    SOCK="$XDG_RUNTIME_DIR/focusradio/mpv.sock"
    E2E_TMP="$E2E_RUN/tmp"; mkdir -p "$E2E_TMP"
    STATIONSFILE="$XDG_DATA_HOME/focusradio/stations.local"
}

teardown() {
    [[ -n "${FR:-}" ]] && "$FR" stop >/dev/null 2>&1
    e2e_stop_server
    [[ -n "${E2E_RUN:-}" ]] && rm -rf "$E2E_RUN"
}

# ---- playback lifecycle ---------------------------------------------------

@test "e2e: play -> now -> stop (local av source)" {
    e2e_write_av_station
    FOCUSRADIO_FADE=0 "$FR" play testav
    run e2e_wait_now testav
    [ "$status" -eq 0 ]
    [[ "$output" == *"testav"* ]]

    "$FR" stop
    run "$FR" now
    [ "$status" -ne 0 ]
    [[ "$output" == *"nothing is playing"* ]]
}

@test "e2e: fade-in ramps the volume up from 0 to 100" {
    e2e_write_av_station
    FOCUSRADIO_FADE=3 "$FR" play testav
    local i v saw_mid=0 reached=0
    for i in $(seq 1 30); do
        v="$(e2e_vol)"
        if [[ "$v" =~ ^[0-9] ]]; then
            awk -v x="$v" 'BEGIN{exit !(x>0 && x<100)}' && saw_mid=1
            if awk -v x="$v" 'BEGIN{exit !(x>=99)}' && [ "$saw_mid" -eq 1 ]; then
                reached=1; break
            fi
        fi
        sleep 0.3
    done
    [ "$reached" -eq 1 ]
}

@test "e2e: timed session fades out and auto-stops itself" {
    e2e_write_av_station
    FOCUSRADIO_FADE=0 "$FR" play testav 8s
    local i gone=0
    for i in $(seq 1 40); do
        "$FR" now >/dev/null 2>&1 || { gone=1; break; }
        sleep 0.5
    done
    [ "$gone" -eq 1 ]
}

# ---- discover (fixture Radio Browser + local stream) ----------------------

@test "e2e: discover verifies and adds a reachable stream, then plays it" {
    local doc="$E2E_TMP/d1"; mkdir -p "$doc"
    e2e_make_audio "$doc/stream.ogg"
    e2e_start_server "$doc"
    e2e_write_search "$doc" \
        "{\"name\":\"Test Local Stream\",\"url_resolved\":\"http://127.0.0.1:$E2E_PORT/stream.ogg\",\"codec\":\"OGG\",\"bitrate\":64}"

    run bash -c "printf '1\n' | FOCUSRADIO_RB_API='http://127.0.0.1:$E2E_PORT' '$FR' discover ambient 2>&1"
    [[ "$output" == *"added as"* ]]
    [ -f "$STATIONSFILE" ]
    grep -q "http://127.0.0.1:$E2E_PORT/stream.ogg" "$STATIONSFILE"

    local slug; slug="$("$FR" _stations | tail -1)"
    FOCUSRADIO_FADE=0 "$FR" play "$slug"
    run e2e_wait_now "$slug"
    [ "$status" -eq 0 ]
    "$FR" stop
}

@test "e2e: discover filters out option-injection and pipe URLs" {
    local doc="$E2E_TMP/d2"; mkdir -p "$doc"
    e2e_make_audio "$doc/stream.ogg"
    e2e_start_server "$doc"
    e2e_write_search "$doc" \
        "{\"name\":\"GoodOne\",\"url_resolved\":\"http://127.0.0.1:$E2E_PORT/stream.ogg\",\"codec\":\"OGG\",\"bitrate\":64}" \
        "{\"name\":\"EvilScript\",\"url_resolved\":\"--script=/tmp/evil.lua\",\"codec\":\"MP3\",\"bitrate\":128}" \
        "{\"name\":\"PipeInject\",\"url_resolved\":\"http://x/a|b|c\",\"codec\":\"MP3\",\"bitrate\":128}"

    run bash -c "printf '\n' | FOCUSRADIO_RB_API='http://127.0.0.1:$E2E_PORT' '$FR' discover ambient 2>&1"
    [[ "$output" == *"GoodOne"* ]]
    [[ "$output" != *"EvilScript"* ]]
    [[ "$output" != *"PipeInject"* ]]
}

@test "e2e: discover skips an unreachable stream (nothing added)" {
    local doc="$E2E_TMP/d3"; mkdir -p "$doc"
    e2e_start_server "$doc"       # no audio file → 404
    e2e_write_search "$doc" \
        "{\"name\":\"DeadStream\",\"url_resolved\":\"http://127.0.0.1:$E2E_PORT/nope.ogg\",\"codec\":\"MP3\",\"bitrate\":128}"

    run bash -c "printf '1\n' | FOCUSRADIO_RB_API='http://127.0.0.1:$E2E_PORT' '$FR' discover ambient 2>&1"
    [[ "$output" == *"0 station(s) added"* ]]
    [ ! -f "$STATIONSFILE" ]
}
