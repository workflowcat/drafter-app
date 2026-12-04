#!/bin/zsh
# Every Python test file in its own process, in parallel, from the repo root; prints the failures and exits 1 on any.
#   zsh scripts/run_tests.sh [python]      (default: .venv/bin/python next to this repo)
#   DRAFTER_TEST_JOBS=4 zsh scripts/run_tests.sh
cd "${0:A:h:h}"
PY=${1:-.venv/bin/python}
[[ -x $PY ]] || PY=${0:A:h:h:h:h}/.venv/bin/python   # a worktree under .worktrees/ uses the main checkout's venv
NCPU=$(sysctl -n hw.ncpu 2>/dev/null || echo 4)
JOBS=${DRAFTER_TEST_JOBS:-$(( NCPU > 8 ? 8 : NCPU ))}
TMP=$(mktemp -d "${TMPDIR:-/tmp}/drafter-pytests.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

tests=(tests/test_*.py(N))
n=${#tests}
(( n == 0 )) && { print "0/0 test files pass"; exit 0; }

# Run each test file in its own process, up to JOBS at a time.
print -rl -- "${tests[@]}" | xargs -P "$JOBS" -I {} zsh -c '
  t="$1"; py="$2"; tmp="$3"
  base="${t:t:r}"
  if "$py" -B "$t" >"$tmp/$base.log" 2>&1; then
    : >"$tmp/$base.ok"
  else
    print -r -- "$t" >"$tmp/$base.fail"
  fi
' _ {} "$PY" "$TMP"

fail=0
for f in "$TMP"/*.fail(N); do
  fail=$((fail+1))
  t=$(<"$f")
  base="${t:t:r}"
  print -r -- "FAIL $t"
  tail -30 "$TMP/$base.log"
done
print "$((n-fail))/$n test files pass ($JOBS jobs)"
(( fail == 0 ))
