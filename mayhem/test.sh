#!/usr/bin/env bash
# mayhem/test.sh — run Mergen's own tests (built by mayhem/build.sh with normal flags):
#  1. upstream's instruction oracle vectors (lifter/test/test_vectors/*.json) through
#     rewrite_microtests, one case per run: each case lifts one instruction and compares the
#     resulting register values/flags against recorded CPU results. A case passes only if the runner
#     prints "[  OK  ] <case>". (One run per case because an unfiltered run also executes upstream's
#     built-in structural tests, one of which segfaults at this commit in
#     isStructuredLoopHeaderShape.) Cases the loader drops for having no oracle are skipped.
#  2. lifter CLI known-answer tests: `lifter <pe> 0x140001000` on the PE fixtures in
#     mayhem/fuzz_lifter_pe/testsuite must produce an output.ll whose lifted function returns the
#     value listed in mayhem/testdata/expected.txt.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
cd "$SRC"

emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

MICRO="$SRC/build-tests/rewrite_microtests"
LIFTER="$SRC/build-tests/lifter"
for b in "$MICRO" "$LIFTER"; do
  [ -x "$b" ] || { echo "missing $b — run mayhem/build.sh first" >&2; emit_ctrf mergen-tests 0 1; exit 1; }
done

passed=0 failed=0 skipped=0
for vec in lifter/test/test_vectors/oracle_vectors.json lifter/test/test_vectors/oracle_vectors_full_handlers.json; do
  names=$(grep -oE '"name"[[:space:]]*:[[:space:]]*"[^"]+"' "$vec" | sed -E 's/.*"([^"]+)"$/\1/')
  [ -n "$names" ] || { echo "no cases in $vec" >&2; failed=$((failed + 1)); continue; }
  while IFS= read -r name; do
    out=$(MERGEN_TEST_VECTORS="$vec" "$MICRO" "$name" 2>/dev/null)
    if grep -qxF "[  OK  ] $name" <<<"$out"; then
      passed=$((passed + 1))
    elif grep -qxF "All instruction microtests passed" <<<"$out"; then
      # the loader drops cases without an oracle (oracle_mode "none", e.g. cpuid/rdtsc/ret)
      skipped=$((skipped + 1))
    else
      failed=$((failed + 1)); echo "FAIL microtest $name ($vec)"
    fi
  done <<<"$names"
done

work=$(mktemp -d "${TMPDIR:-/tmp}/mergen-test.XXXXXX")
trap 'rm -rf "$work"' EXIT
while read -r name value; do
  [ -n "$name" ] || continue
  pe="$SRC/mayhem/fuzz_lifter_pe/testsuite/$name.pe"
  rm -f "$work/output.ll"
  (cd "$work" && "$LIFTER" "$pe" 0x140001000 >/dev/null 2>&1)
  if [ -f "$work/output.ll" ] && grep -qE "^[[:space:]]*ret i64 $value\$" "$work/output.ll"; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1)); echo "FAIL lifter $name: expected 'ret i64 $value'"
  fi
done < "$SRC/mayhem/testdata/expected.txt"

echo "mergen tests: passed=$passed failed=$failed skipped=$skipped"
emit_ctrf mergen-tests "$passed" "$failed" "$skipped"
