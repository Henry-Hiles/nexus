# shellcheck shell=bash

files=()
flutter_args=()
for arg in "$@"; do
    if [[ "$arg" == *.dart ]]; then files+=("$arg"); else flutter_args+=("$arg"); fi
done
if [[ ${#files[@]} -eq 0 ]]; then files=(integration_test/*_test.dart); fi

# Two homeservers, each with a LiveKit SFU, as calls between homeservers use
# both (MSC4195)
homeserver="http://localhost:8448"
remote_homeserver="http://localhost:8449"
livekit="ws://127.0.0.1:7880"
remote_livekit="ws://127.0.0.1:7890"
livekit_key="nexus-e2e"
livekit_secret="nexus-e2e-secret-long-enough-for-livekit"

for url in "$homeserver" "$remote_homeserver" "${livekit/ws:/http:}" "${remote_livekit/ws:/http:}"; do
    if curl -s -o /dev/null "$url"; then
        echo "Something is already using $url, like another e2e run." >&2
        exit 1
    fi
done

work="$(mktemp -d)"
pids=()
# shellcheck disable=SC2329 # Run by the trap
cleanup() {
    for pid in "${pids[@]}"; do
        kill "$pid" 2>/dev/null && wait "$pid" 2>/dev/null
    done
    rm -rf "$work"
}
trap cleanup EXIT

# Federation needs TLS, from a CA only the homeservers trust. They take plain
# HTTP too, for everything else.
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 1 \
    -subj "/CN=Nexus e2e" -addext basicConstraints=critical,CA:TRUE \
    -keyout "$work/ca.key" -out "$work/ca.pem" 2> /dev/null
openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=localhost" \
    -keyout "$work/tls.key" -out "$work/tls.csr" 2> /dev/null
openssl x509 -req -in "$work/tls.csr" -CA "$work/ca.pem" -CAkey "$work/ca.key" \
    -CAcreateserial -days 1 -out "$work/tls.pem" \
    -extfile <(printf 'subjectAltName=DNS:localhost,IP:127.0.0.1\nextendedKeyUsage=serverAuth') \
    2> /dev/null

# macOS checks certificates against its keychain, ignoring SSL_CERT_FILE
trust_any=false
[[ $(uname) == Darwin ]] && trust_any=true

# start_server NAME SERVER_NAME URL LIVEKIT_URL USERS...
start_server() {
    local name="$1" server_name="$2" url="$3" sfu="$4"
    shift 4
    local port="${url##*:}" sfu_port="${sfu##*:}"

    printf 'port: %s\nbind_addresses: [127.0.0.1]\nrtc:\n  tcp_port: %s\n  udp_port: %s\n  node_ip: 127.0.0.1\n  use_external_ip: false\nkeys:\n  %s: %s\n' \
        "$sfu_port" $((sfu_port + 1)) $((sfu_port + 2)) "$livekit_key" "$livekit_secret" \
        > "$work/$name-livekit.yaml"
    echo "Starting LiveKit for $server_name (log: $work/$name-livekit.log)..."
    livekit-server --config "$work/$name-livekit.yaml" > "$work/$name-livekit.log" 2>&1 &
    pids+=($!)

    mkdir -p "$work/$name-db"
    cat > "$work/$name.toml" <<TOML
[global]
server_name = "$server_name"
database_path = "$work/$name-db"
address = ["127.0.0.1", "::1"]
port = $port
# For federating with the other on localhost
ip_range_denylist = []
allow_announcements_check = false
allow_invalid_tls_certificates_yes_i_know_what_the_fuck_i_am_doing_with_this_and_i_know_this_is_insecure = $trust_any

[global.tls]
certs = "$work/tls.pem"
key = "$work/tls.key"
dual_protocol = true

[global.well_known]
client = "$url"

# Calls, through Continuwuity's own LiveKit token service
[global.matrix_rtc.livekit]
url = "$sfu"
api_key = "$livekit_key"
api_secret = "$livekit_secret"
TOML

    local create_users=()
    for user in "$@"; do
        create_users+=(--execute "users create-user $user ${user}pass")
    done
    echo "Starting Continuwuity as $server_name (log: $work/$name.log)..."
    SSL_CERT_FILE="$work/ca.pem" conduwuit -c "$work/$name.toml" "${create_users[@]}" \
        > "$work/$name.log" 2>&1 &
    pids+=($!)
}

# can_log_in URL USERS...
can_log_in() {
    local url="$1"
    shift
    for user in "$@"; do
        curl -sf -XPOST "$url/_matrix/client/v3/login" \
            -d "{\"type\":\"m.login.password\",\"identifier\":{\"type\":\"m.id.user\",\"user\":\"$user\"},\"password\":\"${user}pass\"}" \
            > /dev/null || return 1
    done
}

users=(alice bob carol dave erin)
remote_users=(frank)
start_server local localhost "$homeserver" "$livekit" "${users[@]}"
start_server remote localhost:8449 "$remote_homeserver" "$remote_livekit" "${remote_users[@]}"

# Wait until login succeeds, otherwise you might try to log in before the account is created
attempts=60
until can_log_in "$homeserver" "${users[@]}" && can_log_in "$remote_homeserver" "${remote_users[@]}" &&
    curl -s -o /dev/null "${livekit/ws:/http:}" && curl -s -o /dev/null "${remote_livekit/ws:/http:}"; do
    for pid in "${pids[@]}"; do
        kill -0 "$pid" 2>/dev/null || { tail -n 50 "$work"/*.log; exit 1; }
    done
    (( --attempts )) || { echo "Test users weren't created, or LiveKit didn't start" >&2; exit 1; }
    sleep 0.5
done

GOCACHE="$(go env GOCACHE)"
export GOCACHE

echo "Building the call peer..."
peer="$work/peer"
(cd integration_test/peer && go build -tags sqlite_fts5 -o "$peer" .)
peer_port=8450
cat > "$work/peer-session" <<'SESSION'
read -r server user password
data="$(mktemp -d "$NEXUS_E2E_PEER_DATA/$user.XXXXXX")"
exec "$NEXUS_E2E_PEER" -homeserver "$server" -user "$user" -password "$password" \
    -data "$data" -recovery "$NEXUS_E2E_PEER_DATA/$user.recovery"
SESSION

# Audio and screen capture for calls: PipeWire with a virtual microphone, and
# the wlroots portal sharing sway's output without asking. Only headless, as
# on a desktop these would meet its own.
# shellcheck disable=SC2329
start_media() {
    local config="$1"
    mkdir -p "$config/xdg-desktop-portal" "$config/xdg-desktop-portal-wlr"
    printf '[preferred]\ndefault=wlr\n' > "$config/xdg-desktop-portal/portals.conf"
    printf '[screencast]\nchooser_type=none\noutput_name=HEADLESS-1\nmax_fps=60\n' \
        > "$config/xdg-desktop-portal-wlr/config"
    # Without the real sound cards, or the tests' sounds, like ringing, play
    # out loud
    mkdir -p "$config/wireplumber/wireplumber.conf.d"
    printf 'wireplumber.profiles = { main = { monitor.alsa = disabled, monitor.bluez = disabled } }\n' \
        > "$config/wireplumber/wireplumber.conf.d/e2e.conf"
    export XDG_CONFIG_HOME="$config"
    # Bigger than 1080p, like many desktops, so screen shares get scaled down
    wlr-randr --output HEADLESS-1 --custom-mode 2560x1440 > /dev/null 2>&1 ||
        echo "Couldn't resize the headless output" >&2

    pipewire > "$config/pipewire.log" 2>&1 &
    local attempts=40
    until [[ -S "$XDG_RUNTIME_DIR/pipewire-0" ]]; do
        (( --attempts )) || { echo "PipeWire didn't start" >&2; cat "$config"/*.log >&2; return 1; }
        sleep 0.25
    done
    wireplumber > "$config/wireplumber.log" 2>&1 &
    pipewire-pulse > "$config/pipewire-pulse.log" 2>&1 &
    attempts=40
    until pactl info > /dev/null 2>&1; do
        (( --attempts )) || { echo "PipeWire didn't start" >&2; cat "$config"/*.log >&2; return 1; }
        sleep 0.25
    done
    pactl load-module module-null-sink media.class=Audio/Source/Virtual \
        sink_name=e2e-microphone > /dev/null
    pactl set-default-source e2e-microphone
    pactl load-module module-null-sink sink_name=e2e-speaker > /dev/null
    pactl set-default-sink e2e-speaker

    XDG_DATA_DIRS="$NEXUS_E2E_PORTAL_DATA:${XDG_DATA_DIRS:-}" XDG_CURRENT_DESKTOP=wlroots \
        "$NEXUS_E2E_PORTAL_WLR" > "$config/portal-wlr.log" 2>&1 &
    XDG_DATA_DIRS="$NEXUS_E2E_PORTAL_DATA:${XDG_DATA_DIRS:-}" XDG_CURRENT_DESKTOP=wlroots \
        "$NEXUS_E2E_PORTAL" > "$config/portal.log" 2>&1 &
    attempts=40
    until dbus-send --session --print-reply --dest=org.freedesktop.portal.Desktop \
        /org/freedesktop/portal/desktop org.freedesktop.DBus.Properties.Get \
        string:org.freedesktop.portal.ScreenCast string:version > /dev/null 2>&1; do
        (( --attempts )) || { echo "The portal didn't start" >&2; cat "$config"/portal*.log >&2; return 1; }
        sleep 0.25
    done
}
export -f start_media

# shellcheck disable=SC2329
run_flutter_test() {
    export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS%%;*}"
    # On a desktop, calls use its own audio, as WebRTC aborts without any
    if [[ -n "${NEXUS_E2E_HEADLESS:-}" ]]; then
        trap 'kill $(jobs -p) 2>/dev/null' EXIT
        start_media "$NEXUS_E2E_CONFIG" || return 1
    fi
    local status=0 device=linux
    [[ "$(uname)" == Darwin ]] && device=macos
    # Or another, like an iOS simulator
    flutter test "$@" -d "${NEXUS_E2E_DEVICE:-$device}" || status=$?
    if (( status )) && [[ -n "${NEXUS_E2E_HEADLESS:-}" ]]; then
        for log in "$NEXUS_E2E_CONFIG"/*.log; do
            echo "::group::$(basename "$log")"
            tail -n 200 "$log"
            echo "::endgroup::"
        done
    fi
    return "$status"
}
export -f run_flutter_test

# Its own session bus on Linux, which macOS has no need of
session=()
if [[ "$(uname)" != Darwin ]]; then
    session=(dbus-run-session --config-file="$DBUS_SESSION_CONFIG" --)
fi

status=0
for file in "${files[@]}"; do
    name="$(basename "$file" .dart)"
    mkdir -p "$work/$name/data" "$work/$name/cache" "$work/$name/state" "$work/$name/config" "$work/$name/peer"

    NEXUS_E2E_PEER="$peer" NEXUS_E2E_PEER_DATA="$work/$name/peer" \
        socat "TCP-LISTEN:$peer_port,bind=127.0.0.1,reuseaddr,fork" "EXEC:$BASH $work/peer-session" \
        2> "$work/$name/peer.log" &
    listener=$!
    pids+=("$listener")

    # gomuks logs to the state directory, where it would rotate the user's own logs
    XDG_DATA_HOME="$work/$name/data" XDG_CACHE_HOME="$work/$name/cache" XDG_STATE_HOME="$work/$name/state" \
        NEXUS_E2E_CONFIG="$work/$name/config" \
        "${session[@]}" bash -c 'run_flutter_test "$@"' -- "$file" \
        --dart-define="NEXUS_E2E_HOMESERVER=$homeserver" \
        --dart-define="NEXUS_E2E_REMOTE_HOMESERVER=$remote_homeserver" \
        --dart-define="NEXUS_E2E_LIVEKIT=$livekit" \
        --dart-define="NEXUS_E2E_REMOTE_LIVEKIT=$remote_livekit" \
        --dart-define="NEXUS_E2E_LIVEKIT_KEY=$livekit_key" \
        --dart-define="NEXUS_E2E_LIVEKIT_SECRET=$livekit_secret" \
        --dart-define="NEXUS_E2E_MEDIA=${NEXUS_E2E_HEADLESS:-}" \
        --dart-define="NEXUS_E2E_PEER_PORT=$peer_port" \
        "${flutter_args[@]}" ||
        status=$?
    kill "$listener" 2>/dev/null
    wait "$listener" 2>/dev/null || true
done
exit "$status"