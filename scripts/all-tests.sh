#!/usr/bin/env bash
# The run that earns a commit: spec check, analyze, unit, architecture,
# widget, then end-to-end on both remcode AVDs. Stops at the first failure.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/flutter/bin:$PATH"

scripts/check-spec.sh
flutter analyze
flutter test test/unit
flutter test test/architecture
flutter test test/widget
scripts/e2e.sh remcode-api35-phone
scripts/e2e.sh remcode-api31-phone
