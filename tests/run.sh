#!/usr/bin/env bash
# Executa os testes: tests/run.sh [unit|integration|arquivo.sh ...]
set -uo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
declare -a files=()

if (($# == 0)); then
    files=("$TESTS_DIR"/unit/*.sh "$TESTS_DIR"/integration/*.sh)
else
    for a in "$@"; do
        if [[ -d "$TESTS_DIR/$a" ]]; then files+=("$TESTS_DIR/$a"/*.sh); else files+=("$a"); fi
    done
fi

pass=0 failed=0
declare -a failures=()
for f in "${files[@]}"; do
    [[ -f "$f" ]] || continue
    echo "== ${f#"$TESTS_DIR"/}"
    mapfile -t tests < <(bash -c "source '$TESTS_DIR/lib.sh'; source '$f'; declare -F" | awk '$3 ~ /^test_/ {print $3}')
    for t in "${tests[@]}"; do
        if out=$(bash -c "source '$TESTS_DIR/lib.sh'; source '$f'; $t" 2>&1); then
            printf '  ok    %s\n' "$t"; pass=$((pass + 1))
        else
            printf '  FALHA %s\n' "$t"; printf '%s\n' "$out" | sed 's/^/        /' | tail -n 15
            failed=$((failed + 1)); failures+=("${f##*/}:$t")
        fi
    done
done

echo
echo "Resultado: $pass passaram, $failed falharam"
((failed == 0)) || { printf '  - %s\n' "${failures[@]}"; exit 1; }
