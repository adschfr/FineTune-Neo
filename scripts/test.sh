#!/bin/bash
set -uo pipefail

# Runs the unit tests (FineTuneTests) the way the fork is built: ad-hoc signed,
# hardened runtime off. Uses its own DerivedData so it never touches the Release
# build of install-neo.sh. Bare names pick test classes in FineTuneTests, the fast way
# to check a change while working on it (run the whole bundle once before committing):
#   ./scripts/test.sh SettingsManagerTests DeviceRowSubtitleTests
# Other arguments go to xcodebuild (put class names before them), e.g.
#   ./scripts/test.sh -only-testing:FineTuneTests/SettingsManagerTests/testDefaults

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
BUILD_DIR="$PROJECT_DIR/build"
TEST_DIR="$BUILD_DIR/test"
RESULT="$TEST_DIR/TestResults.xcresult"
LOG="$TEST_DIR/test.log"

# xcode-select may point at the Command Line Tools
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

mkdir -p "$TEST_DIR"
rm -rf "$RESULT"

# Default to the whole unit test bundle unless the caller picked tests.
SELECTION=(-only-testing:FineTuneTests)
# A word after an option such as -parallel-testing-enabled is that option's value.
ARGS=()
VALUE_NEXT=no
for arg in "$@"; do
    if [ "$VALUE_NEXT" = yes ]; then
        ARGS+=("$arg"); VALUE_NEXT=no; continue
    fi
    case "$arg" in
        -only-testing:*) SELECTION=(); ARGS+=("$arg") ;;
        -*:*|*=*) ARGS+=("$arg") ;;
        -*) ARGS+=("$arg"); VALUE_NEXT=yes ;;
        *) SELECTION=(); ARGS+=("-only-testing:FineTuneTests/$arg") ;;
    esac
done

START="$(date '+%Y-%m-%d %H:%M:%S')"
echo "==> Testing (log: $LOG)..."
xcodebuild -project "$PROJECT_DIR/FineTune.xcodeproj" \
    -scheme FineTune \
    -destination 'platform=macOS' \
    -derivedDataPath "$TEST_DIR" \
    -clonedSourcePackagesDirPath "$BUILD_DIR/SourcePackages" \
    -resultBundlePath "$RESULT" \
    ${SELECTION[@]+"${SELECTION[@]}"} \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
    ENABLE_HARDENED_RUNTIME=NO \
    ${ARGS[@]+"${ARGS[@]}"} \
    test > "$LOG" 2>&1
STATUS=$?

grep -E ": (warning|error):" "$LOG" | sed "s#$PROJECT_DIR/##" | sort -u

SUMMARY="$TEST_DIR/summary.json"
if xcrun xcresulttool get test-results summary --path "$RESULT" > "$SUMMARY" 2>/dev/null; then
    field() { plutil -extract "$1" raw -o - "$SUMMARY" 2>/dev/null; }
    echo "==> $(field result): $(field passedTests) passed, $(field failedTests) failed, $(field skippedTests) skipped, $(field expectedFailures) known issues of $(field totalTestCount)"
    if [ $STATUS -eq 0 ] && [ "$(field totalTestCount)" = "0" ]; then
        echo "No tests matched the selection."
        STATUS=1
    fi
fi

# A unit test run must never make macOS ask the user for a permission.
PROMPTS="$(/usr/bin/log show --start "$START" --style compact \
    --predicate 'process == "tccd" AND eventMessage CONTAINS "AUTHREQ_PROMPTING" AND eventMessage CONTAINS "FineTuneNeo.dev"' 2>/dev/null \
    | grep -o 'service=kTCCService[A-Za-z]*' | sort -u | tr '\n' ' ')"
if [ -n "$PROMPTS" ]; then
    echo "Tests made macOS show permission prompts: $PROMPTS"
    STATUS=1
fi

if [ $STATUS -ne 0 ]; then
    grep -E "failed on|recorded an issue" "$LOG" | head -30
    echo "Tests failed, full log: $LOG"
fi
exit $STATUS
