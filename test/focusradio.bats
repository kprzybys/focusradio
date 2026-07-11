#!/usr/bin/env bats
#
# Unit tests for the pure-logic helpers in focusradio.
# Run with:  bats test/
#
# The script is sourced (its `main` is guarded so it doesn't run on source),
# giving direct access to its functions. A throwaway XDG_DATA_HOME keeps the
# real ~/.local/share/focusradio untouched.

setup() {
    export XDG_DATA_HOME="$BATS_TEST_TMPDIR/xdgdata"
    # shellcheck disable=SC1090
    source "$BATS_TEST_DIRNAME/../focusradio"
    set +euo pipefail          # relax the strict flags the script turns on
}

write_user_stations() {        # each arg is one name|url|desc line
    mkdir -p "$DATA_DIR"
    printf '%s\n' "$@" > "$STATIONSFILE"
}

# ---- parse_duration -------------------------------------------------------

@test "parse_duration: 50m -> 3000s" {
    run parse_duration 50m
    [ "$status" -eq 0 ]
    [ "$output" = "3000" ]
}

@test "parse_duration: 1h -> 3600s" {
    run parse_duration 1h
    [ "$output" = "3600" ]
}

@test "parse_duration: 90s -> 90s" {
    run parse_duration 90s
    [ "$output" = "90" ]
}

@test "parse_duration: bare number is minutes" {
    run parse_duration 50
    [ "$output" = "3000" ]
}

@test "parse_duration: garbage -> empty" {
    run parse_duration abc
    [ -z "$output" ]
}

@test "parse_duration: mixed garbage -> empty" {
    run parse_duration 50x
    [ -z "$output" ]
}

# ---- all_stations ---------------------------------------------------------

@test "all_stations: lists built-ins when no user file" {
    run all_stations
    [ "$status" -eq 0 ]
    [[ "$output" == *"drone|https://somafm.com/dronezone.pls|"* ]]
}

@test "all_stations: returns success (rc 0) with no user file" {
    # regression: an earlier version returned non-zero here and set -e killed
    # discover before it could show anything
    run all_stations
    [ "$status" -eq 0 ]
}

@test "all_stations: merges the user file" {
    write_user_stations 'myfav|http://x/y|My Fav'
    run all_stations
    [[ "$output" == *$'\nmyfav|http://x/y|My Fav'* || "$output" == *"myfav|http://x/y|My Fav"* ]]
}

@test "all_stations: drops blank lines" {
    local base after
    base="$(all_stations | wc -l)"
    write_user_stations 'a|http://u|d' '' '' 'b|http://u2|d2'
    after="$(all_stations | wc -l)"
    [ "$after" -eq "$((base + 2))" ]
}

# ---- station_url ----------------------------------------------------------

@test "station_url: resolves a built-in" {
    run station_url drone
    [ "$output" = "https://somafm.com/dronezone.pls" ]
}

@test "station_url: unknown station -> empty" {
    run station_url doesnotexist
    [ -z "$output" ]
}

@test "station_url: resolves a user-added station" {
    write_user_stations 'myfav|http://x/y|F'
    run station_url myfav
    [ "$output" = "http://x/y" ]
}

@test "station_url: built-in wins over a user override of the same name" {
    write_user_stations 'drone|http://evil/override|x'
    run station_url drone
    [ "$output" = "https://somafm.com/dronezone.pls" ]
}

# ---- station_slug ---------------------------------------------------------

@test "station_slug: alnum, truncated to 12" {
    run station_slug "Ambient Sleeping Pill"
    [ "$output" = "ambientsleep" ]
}

@test "station_slug: collision with a built-in gets a numeric suffix" {
    run station_slug "Drone"
    [ "$output" = "drone2" ]
}

@test "station_slug: name with no ascii-alnum falls back to station<n>" {
    run station_slug "Спокойное радио"
    [ "$output" = "station2" ]     # 'station' is a built-in, so first free is station2
}

# ---- valid_stream_url -----------------------------------------------------

@test "valid_stream_url: accepts https" {
    run valid_stream_url "https://ok.example/stream"
    [ "$status" -eq 0 ]
}

@test "valid_stream_url: accepts http" {
    run valid_stream_url "http://ok.example/a"
    [ "$status" -eq 0 ]
}

@test "valid_stream_url: rejects mpv option-injection URL" {
    run valid_stream_url "--script=/tmp/evil.lua"
    [ "$status" -ne 0 ]
}

@test "valid_stream_url: rejects a pipe (stations.local corruption)" {
    run valid_stream_url "http://x/a|drone|http://evil"
    [ "$status" -ne 0 ]
}

@test "valid_stream_url: rejects a non-http scheme" {
    run valid_stream_url "ftp://x/y"
    [ "$status" -ne 0 ]
}

@test "valid_stream_url: rejects whitespace" {
    run valid_stream_url "http://x/a b"
    [ "$status" -ne 0 ]
}

# ---- ensure_run_dir (the /tmp fallback branch) ----------------------------

@test "ensure_run_dir: creates a private 0700 directory" {
    unset XDG_RUNTIME_DIR
    RUN_DIR="$BATS_TEST_TMPDIR/rd-fresh"
    run ensure_run_dir
    [ "$status" -eq 0 ]
    [ -d "$RUN_DIR" ]
    [ "$(stat -c '%a' "$RUN_DIR")" = "700" ]
}

@test "ensure_run_dir: refuses a pre-planted symlink" {
    unset XDG_RUNTIME_DIR
    RUN_DIR="$BATS_TEST_TMPDIR/rd-link"
    mkdir -p "$BATS_TEST_TMPDIR/rd-target"
    ln -s "$BATS_TEST_TMPDIR/rd-target" "$RUN_DIR"
    run ensure_run_dir
    [ "$status" -ne 0 ]
}

@test "ensure_run_dir: tightens an existing 0755 dir to 0700" {
    unset XDG_RUNTIME_DIR
    RUN_DIR="$BATS_TEST_TMPDIR/rd-loose"
    mkdir -m 755 "$RUN_DIR"
    run ensure_run_dir
    [ "$status" -eq 0 ]
    [ "$(stat -c '%a' "$RUN_DIR")" = "700" ]
}
