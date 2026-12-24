#!/usr/bin/env bash
# Runs on this Mac what GitHub's CI can't be counted on for, as it often has no macOS runner: SwiftLint, a build of
# every target, the unit tests, the specs and the analyzer rules. Run it before opening a pull request (`make check`).
# A pull request's own jobs run the tests on Linux. It doesn't run the acceptance or regression tests, which have
# targets of their own.
#
# Every step runs, whatever the ones before it found, but those that need the build stop if it fails. It exits with 1 if
# any step failed. Each step's output is kept in .build/check-logs.
#
# The analyzer needs a compile command for every file, which a build prints only for the files it compiles. So this
# marks every Swift file as changed, and the next build compiles SwiftMutator again, but not its dependencies.
set -uo pipefail

cd "$(dirname "$0")/.." || exit 2
# Without the shared config, SwiftLint uses its own default rules, and reports hundreds of violations that aren't any.
if [ ! -f ../SwiftLintConfig/.swiftlint.yml ]; then
    echo "error: SwiftLint's rules aren't at ../SwiftLintConfig. To get them:" >&2
    echo "  git clone https://github.com/Joseph-Cursio/SwiftLintConfig.git ../SwiftLintConfig" >&2
    exit 2
fi
logs="$PWD/.build/check-logs"
rm -rf "$logs"
mkdir -p "$logs"

# Swift 6.4 drops a pin from Package.resolved that Swift 6.3 needs (CONTRIBUTING.md): take that back, unless the file
# had changes before.
if git diff --quiet HEAD -- Package.resolved; then
    trap 'git checkout --quiet HEAD -- Package.resolved' EXIT
fi

failed=()

# step <name> <command>…: runs the command with its output in the step's log, and says how it went.
step() {
    local name=$1 started=$SECONDS status=0
    local log="$logs/${name// /-}.log"
    shift
    printf '%s… ' "$name"
    "$@" > "$log" 2>&1 || status=$?
    local took=$((SECONDS - started))
    if [ "$status" = 0 ]; then
        printf 'passed (%dm%02ds)\n' $((took / 60)) $((took % 60))
        return 0
    fi
    printf 'FAILED (%dm%02ds)\n' $((took / 60)) $((took % 60))
    grep -E 'error:|warning: .*\(|Test Case .* failed|recorded an issue' "$log" | head -n 20 || true
    echo "  All of it: $log"
    failed+=("$name")
    return 1
}

build() {
    git ls-files -z --cached --others --exclude-standard -- '*.swift' | xargs -0 touch -c
    swift build --build-tests -v --force-resolved-versions
}

# tests <filter> <pattern>: `swift test` exits 0 when the filter matches nothing, so the pattern must be in its output.
tests() {
    local output
    output=$(mktemp)
    SNAPSHOT_TESTING_RECORD=never swift test --skip-build --force-resolved-versions --filter "$1" 2>&1 | tee "$output"
    local status=${PIPESTATUS[0]}
    if [ "$status" = 0 ] && ! grep -qE "$2" "$output"; then
        echo "error: no tests ran for --filter '$1'."
        status=1
    fi
    rm -f "$output"
    return "$status"
}

# Every shared analyzer rule but unused_import, over every file. Each on its own, as SwiftLint 0.65.1 crashes running
# several at once.
analyzer_rules() {
    local rules rule status=0
    rules=$(awk '/^analyzer_rules:/ { f = 1; next } f && /^  - / && $2 != "unused_import" { print $2 } f && !/^  - / { f = 0 }' \
        ../SwiftLintConfig/.swiftlint.yml)
    [ -n "$rules" ] || { echo "error: no analyzer_rules in ../SwiftLintConfig/.swiftlint.yml."; return 1; }
    for rule in $rules; do
        Scripts/ci-swiftlint-analyze.sh "$logs/build.log" "$rule" all || status=1
    done
    return "$status"
}

# In the files changed since the branch left main, as on a pull request, and those not committed yet.
unused_imports() {
    local base
    base=$(git merge-base origin/main HEAD) || return 1
    Scripts/ci-swiftlint-analyze.sh "$logs/build.log" unused_import changed-since "$base" --jobs "$(sysctl -n hw.ncpu)"
}

step 'SwiftLint' swiftlint lint --strict
if step 'build' build; then
    step 'unit tests' tests '^muterTests\.' 'Executed [1-9][0-9]* tests?'
    step 'specs' tests '^muterSpecs\.' 'Test scenario\(_:\) with [1-9][0-9]* test cases?'
    step 'unused imports' unused_imports
    step 'analyzer rules' analyzer_rules
fi

if [ ${#failed[@]} -gt 0 ]; then
    echo "Failed: $(IFS=,; echo "${failed[*]}" | sed 's/,/, /g')"
    exit 1
fi
echo "Every check passed."
