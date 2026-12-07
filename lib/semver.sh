# shellcheck shell=bash
# ==============================================================================
# Comparação semântica de versões (nunca lexicográfica).
# ==============================================================================

# version_extract "<texto>" → primeira ocorrência de N.N[.N...]
version_extract() {
    local text=$1
    if [[ "$text" =~ ([0-9]+(\.[0-9]+)+) ]]; then
        printf '%s' "${BASH_REMATCH[1]}"
    elif [[ "$text" =~ (^|[^0-9])([0-9]+)([^0-9]|$) ]]; then
        printf '%s' "${BASH_REMATCH[2]}"
    fi
}

# semver_cmp A B → imprime -1, 0 ou 1. Ignora prefixo "v", metadados (+) e
# trata pré-release (-rc) como menor que a versão final correspondente.
semver_cmp() {
    local a=${1#v} b=${2#v} pa="" pb=""
    a=${a%%+*}; b=${b%%+*}
    [[ "$a" == *-* ]] && { pa=${a#*-}; a=${a%%-*}; }
    [[ "$b" == *-* ]] && { pb=${b#*-}; b=${b%%-*}; }
    local -a A B
    IFS=. read -r -a A <<<"$a"
    IFS=. read -r -a B <<<"$b"
    local n=$(( ${#A[@]} > ${#B[@]} ? ${#A[@]} : ${#B[@]} )) i x y
    for ((i = 0; i < n; i++)); do
        x=${A[i]:-0}; y=${B[i]:-0}
        x=${x//[^0-9]/}; y=${y//[^0-9]/}
        x=$((10#${x:-0})); y=$((10#${y:-0}))
        if ((x > y)); then echo 1; return; fi
        if ((x < y)); then echo -1; return; fi
    done
    if [[ -z "$pa" && -n "$pb" ]]; then echo 1; return; fi
    if [[ -n "$pa" && -z "$pb" ]]; then echo -1; return; fi
    if [[ "$pa" < "$pb" ]]; then echo -1; return; fi
    if [[ "$pa" > "$pb" ]]; then echo 1; return; fi
    echo 0
}

semver_ge() { [[ "$(semver_cmp "$1" "$2")" -ge 0 ]]; }
semver_gt() { [[ "$(semver_cmp "$1" "$2")" -gt 0 ]]; }

# _single_constraint VERSION "OPvX" — suporta >=, >, <=, <, =, ^, ~, x/*
_single_constraint() {
    local v=$1 c=$2 op target r
    [[ -z "$c" || "$c" == "*" || "$c" == "x" ]] && return 0
    if [[ "$c" =~ ^(\>=|\<=|\>|\<|=|\^|~)?[[:space:]]*v?([0-9][0-9A-Za-z.+-]*)$ ]]; then
        op=${BASH_REMATCH[1]:-=}; target=${BASH_REMATCH[2]}
    else
        return 2
    fi
    target=${target//.x/.0}; target=${target//.\*/.0}
    r=$(semver_cmp "$v" "$target")
    case "$op" in
        '>=') ((r >= 0)) ;;
        '>')  ((r > 0)) ;;
        '<=') ((r <= 0)) ;;
        '<')  ((r < 0)) ;;
        '=')  ((r == 0)) ;;
        '^')  ((r >= 0)) && [[ "${v%%.*}" == "${target%%.*}" ]] ;;
        '~')  local vm tm; vm=$(cut -d. -f1-2 <<<"$v"); tm=$(cut -d. -f1-2 <<<"$target")
              ((r >= 0)) && [[ "$vm" == "$tm" ]] ;;
    esac
}

# version_satisfies VERSION "RANGE" — RANGE no estilo npm: ">=22.5.0",
# ">=18 <23", "^20 || >=22". Retorna 0 se satisfeito, 1 se não, 2 se inválido.
version_satisfies() {
    local v=$1 range=$2 alt part ok rc
    [[ -z "$range" ]] && return 0
    range=${range//\|\|/$'\n'}
    while IFS= read -r alt; do
        alt=$(sed -E 's/(>=|<=|>|<|=|\^|~)[[:space:]]+/\1/g' <<<"$alt")
        ok=1
        for part in $alt; do
            _single_constraint "$v" "$part"; rc=$?
            ((rc == 2)) && return 2
            ((rc != 0)) && { ok=0; break; }
        done
        ((ok)) && return 0
    done <<<"$range"
    return 1
}
