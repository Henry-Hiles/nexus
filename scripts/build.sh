#!/usr/bin/env bash
# Generates code, then with arguments, builds them like `flutter build`,
# e.g. scripts/build.sh macos
set -euo pipefail

cd "$(dirname "$0")/.."

flutter pub get --enforce-lockfile
# Built from source rather than downloaded, so F-Droid's build matches
if [[ ${1:-} == apk ]]; then bash scripts/build_avif_native.sh; fi
dart scripts/generate.dart
flutter pub run build_runner build

if (($#)); then flutter build "$@" --dart-define=GIT_COMMIT="$(git rev-parse HEAD)"; fi
