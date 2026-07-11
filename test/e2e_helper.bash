# Helpers for the end-to-end tests (test/e2e.bats).
#
# The tests drive the real focusradio binary against local, hermetic
# resources: an av://lavfi source for playback, and a throwaway HTTP server
# that plays both Radio Browser (fixture JSON) and stream host (a generated
# ogg) so discover can be exercised without touching the network.

# Start a threading HTTP server rooted at $1 on an ephemeral port.
# Sets E2E_PORT and E2E_SRV_PID. Threading matters: mpv opens more than one
# connection and a single-threaded server would stall it.
e2e_start_server() {
    local docroot="$1"
    cat > "$E2E_TMP/server.py" <<'PY'
import http.server, sys, os
os.chdir(sys.argv[1])
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
print(srv.server_address[1], flush=True)
srv.serve_forever()
PY
    python3 "$E2E_TMP/server.py" "$docroot" > "$E2E_TMP/port" 2>/dev/null &
    E2E_SRV_PID=$!
    disown 2>/dev/null || true          # keep bats from waiting on it
    local i
    for i in $(seq 1 50); do
        E2E_PORT="$(cat "$E2E_TMP/port" 2>/dev/null)"
        [[ -n "$E2E_PORT" ]] && return 0
        sleep 0.1
    done
    return 1
}

e2e_stop_server() {
    [[ -n "${E2E_SRV_PID:-}" ]] && kill "$E2E_SRV_PID" 2>/dev/null
    return 0
}

# Generate a ~20s ogg at $1 (long enough that verify_stream reliably sees
# playback within its 15s window).
e2e_make_audio() {
    ffmpeg -hide_banner -loglevel error -f lavfi \
        -i "anoisesrc=color=brown:d=20" -ac 1 -ar 22050 -y "$1"
}

# Write the Radio Browser fixture (the JSON body served for any search query).
# Args are raw JSON object strings.
e2e_write_search() {
    local doc="$1"; shift
    mkdir -p "$doc/json/stations"
    { printf '['; local first=1 o
      for o in "$@"; do [[ $first -eq 1 ]] || printf ','; printf '%s' "$o"; first=0; done
      printf ']'
    } > "$doc/json/stations/search"
}

# Add a local av://lavfi station to the user's stations file.
e2e_write_av_station() {
    mkdir -p "$XDG_DATA_HOME/focusradio"
    printf 'testav|av://lavfi:anoisesrc=color=brown:sample_rate=44100|Test AV\n' \
        > "$XDG_DATA_HOME/focusradio/stations.local"
}

# Current mpv volume over the running session's socket ("-" if unavailable).
e2e_vol() {
    echo '{ "command": ["get_property", "volume"] }' \
        | socat -t 1 - "$SOCK" 2>/dev/null | jq -r '.data // "-"'
}

# Poll `now` until it reports $1 is playing (or give up). Echoes the last output.
e2e_wait_now() {
    local want="$1" i out
    for i in $(seq 1 30); do
        out="$("$FR" now 2>&1)"
        [[ "$out" == *"$want"* ]] && { echo "$out"; return 0; }
        sleep 0.3
    done
    echo "$out"
    return 1
}
