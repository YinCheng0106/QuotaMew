#!/bin/bash
# Run manually. No signing credentials, release publication, or live provider tests.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
if [[ -n "${QUOTAMEW_WEBSITE_REPO:-}" && -z "${BUN_BINARY:-}" ]]; then
    BUN_BINARY="$(type -P bun)" || { echo "The website cross-check requires Bun." >&2; exit 1; }
    export BUN_BINARY
fi
export PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
for flag in QUOTAPULSE_RUN_LIVE_CODEX_TEST QUOTAPULSE_RUN_LIVE_NOTIFICATION_TEST \
    QUOTAMEW_RUN_LIVE_ACTIVITY_TEST QUOTAMEW_RUN_LIVE_ACTIVITY_SERVICE_TEST \
    QUOTAMEW_RUN_LIVE_ACTIVITY_MODEL_TEST QUOTAMEW_RUN_LIVE_ACTIVITY_WINDOW_TEST \
    QUOTAMEW_RUN_ACTIVITY_RESOURCE_TEST QUOTAMEW_M4_RENDER_DIR QUOTAMEW_SURFACE_RENDER_DIR; do
    unset "$flag" "TEST_RUNNER_$flag"
done

build() {
    local configuration="$1" derived="$2"
    shift 2
    xcodebuild -quiet -project QuotaMew.xcodeproj -scheme QuotaMew \
        -destination "platform=macOS,arch=$(uname -m)" -jobs 2 -parallel-testing-enabled NO \
        -configuration "$configuration" -derivedDataPath "$derived" \
        CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= "$@"
}

root="$(mktemp -d /private/tmp/quotamew-checks.XXXXXXXX)"
trap 'python3 -c "import shutil, sys; shutil.rmtree(sys.argv[1])" "$root"' EXIT
if [[ $# == 0 ]]; then
    debug="$root/debug"
    release="$root/release"
    results="$root/tests.xcresult"
    build Debug "$debug" clean build
    if build Debug "$debug" test -resultBundlePath "$results" >/dev/null 2>&1; then
        :
    else
        status=$?
        echo "XCTest failed (xcodebuild $status). Bounded failure summary:" >&2
        xcrun xcresulttool get test-results summary --path "$results" 2>/dev/null |
            python3 -B script/verify_results.py --failures >&2 || echo "Summary unavailable." >&2
        if (cd / && /usr/bin/python3 -c 'import json, selectors, signal') >/dev/null 2>&1; then
            echo "Fixture runtime imports succeeded outside XCTest." >&2
        else
            echo "Fixture runtime imports failed outside XCTest (status $?)." >&2
        fi
        exit "$status"
    fi
    build Release "$release" clean build
elif [[ $# == 4 && $1 == --check-existing ]]; then
    echo "Rechecking existing products and results. Source revision is not attested."
    debug="$2"
    release="$3"
    results="$4"
else
    echo "Usage: bash scripts/verify-local.sh [--check-existing DEBUG_DD RELEASE_DD TESTS.xcresult]" >&2
    exit 64
fi

build Debug "$debug" test-without-building -enumerate-tests -test-enumeration-style flat \
    -test-enumeration-format json -test-enumeration-output-path "$root/inventory.json"
xcrun xcresulttool get test-results tests --path "$results" | python3 -B script/verify_results.py "$root/inventory.json"
python3 -B script/check_builds.py "$debug/Build/Products/Debug/QuotaMew.app" \
    "$release/Build/Products/Release/QuotaMew.app"
python3 -B -m unittest discover -s script/tests
git diff --check
git diff --cached --check
