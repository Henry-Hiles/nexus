# shellcheck shell=bash
# The end-to-end tests, on a new iOS simulator, with Xcode and Flutter.

runtime() {
    xcrun simctl list runtimes available -j | jq '[.runtimes[] | select(.platform == "iOS")] | last // empty'
}
if [[ -z "$(runtime)" ]]; then
    xcodebuild -downloadPlatform iOS
fi
# An iPhone that runtime supports, as not every one Xcode knows does
type="$(runtime | jq -r '[.supportedDeviceTypes[] | select(.productFamily == "iPhone")] | last | .identifier')"
udid="$(xcrun simctl create nexus-e2e "$type" "$(runtime | jq -r .identifier)")"
trap 'xcrun simctl shutdown "$udid"; xcrun simctl delete "$udid"' EXIT
xcrun simctl boot "$udid"
xcrun simctl bootstatus "$udid" > /dev/null
xcrun simctl privacy "$udid" grant microphone nexus.federated.nexus

NEXUS_E2E_DEVICE="$udid" nexus-e2e "$@"
