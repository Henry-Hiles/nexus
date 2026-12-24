# shellcheck shell=bash
# The end-to-end tests, on a new iOS simulator, with Xcode and Flutter.

if [[ -z "${SIMULATOR_UDID:-}" ]]; then
    exec with-ios-simulator --app nexus.federated.nexus --grant microphone -- "$0" "$@"
fi

# Simulators only run debug builds
NEXUS_E2E_DEVICE="$SIMULATOR_UDID" NEXUS_E2E_MODE=debug nexus-e2e "$@"
