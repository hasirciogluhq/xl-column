#!/usr/bin/env bash
# The tests at -O0 and -O2, then the example, whose output must be test/logs.out.
set -u
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail=0

for opt in -O0 -O2; do
  echo "== xl test $opt"
  timeout 300 xl test "$opt" || fail=1
done

echo "== examples/logs.xl"
xl build examples/logs.xl -O2 -o "$work/logs.exe" || exit 1
"$work/logs.exe" | tr -d '\r' | diff - <(tr -d '\r' <test/logs.out) || fail=1
exit $fail
