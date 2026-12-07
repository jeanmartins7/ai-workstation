#!/usr/bin/env bash
# Mini framework de testes (sem dependências externas).
# Cada arquivo de teste define funções test_*; tests/run.sh executa cada uma em subshell.

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AIWS_ROOT="$(cd "$TESTS_DIR/.." && pwd)"
export AIWS_ROOT NO_COLOR=1

fail() { printf '    FALHA: %s\n' "$*" >&2; exit 1; }

assert_eq() { [[ "$1" == "$2" ]] || fail "${3:-assert_eq}: esperado [$2], obtido [$1]"; }
assert_ok() { "$@" || fail "esperado sucesso: $*"; }
assert_fail() { ! "$@" || fail "esperado falha: $*"; }
assert_contains() { [[ "$1" == *"$2"* ]] || fail "${3:-assert_contains}: [$2] não encontrado em: ${1:0:400}"; }
assert_not_contains() { [[ "$1" != *"$2"* ]] || fail "${3:-assert_not_contains}: [$2] não deveria aparecer"; }
assert_file() { [[ -e "$1" ]] || fail "arquivo ausente: $1"; }
assert_no_file() { [[ ! -e "$1" ]] || fail "arquivo não deveria existir: $1"; }

# Carrega as bibliotecas do aiws no processo de teste
load_libs() {
    local f
    for f in common distro detection catalog downloads adapters reporting discovery ui; do
        # shellcheck disable=SC1090
        source "$AIWS_ROOT/lib/$f.sh"
    done
}

# Cria um HOME descartável e um PATH com stubs (tests/fixtures/bin) antes do sistema.
# Variáveis: FAKE_NODE_VERSION (padrão 22.11.0)
sandbox() {
    SANDBOX=$(mktemp -d)
    export HOME="$SANDBOX/home" XDG_CONFIG_HOME="$SANDBOX/home/.config" XDG_STATE_HOME="$SANDBOX/home/.local/state" \
        XDG_CACHE_HOME="$SANDBOX/home/.cache" XDG_DATA_HOME="$SANDBOX/home/.local/share"
    mkdir -p "$HOME"
    export STUB_LOG="$SANDBOX/stub.log"
    : >"$STUB_LOG"
    export PATH="$TESTS_DIR/fixtures/bin:/usr/bin:/bin"
    export FAKE_NODE_VERSION="${FAKE_NODE_VERSION:-22.11.0}"
    # Distro determinística: os testes usam os stubs do pacman, salvo override explícito
    export AIWS_DISTRO="${AIWS_DISTRO:-arch}"
    if declare -F aiws_distro_init >/dev/null; then aiws_distro_init; fi
    trap 'rm -rf "$SANDBOX"' EXIT
}

aiws() { "$AIWS_ROOT/bin/aiws" "$@"; }
