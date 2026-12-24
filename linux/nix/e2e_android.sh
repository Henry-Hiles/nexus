# shellcheck shell=bash
# The end-to-end tests, on ANDROID_SERIAL, or a new emulator, granted what
# calls use.

if [[ -z "${ANDROID_SERIAL:-}" ]]; then
    exec with-android-emulator --app nexus.federated.nexus.profile \
        --grant RECORD_AUDIO --grant CAMERA --grant POST_NOTIFICATIONS -- "$0" "$@"
fi

# The homeservers, LiveKit's signaling and the call peer that e2e.sh serves, as
# the device's localhost is its own
for port in 8448 8449 7880 7890 8450; do
    adb reverse "tcp:$port" "tcp:$port" > /dev/null
done
# And LiveKit's media at an address the emulator reaches through its NAT, which
# only forwards TCP
NEXUS_E2E_NODE_IP="$(ip -4 route get 1.1.1.1 | grep -oP "src \K[0-9.]+")"
export NEXUS_E2E_NODE_IP

NEXUS_E2E_DEVICE="$ANDROID_SERIAL" nexus-e2e "$@"
