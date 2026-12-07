#!/usr/bin/env bash
# shellcheck shell=bash
# ==============================================================================
# aiws - detecção de versões e verificação de pré-requisitos (somente leitura)
# ==============================================================================

[[ -n "${_AIWS_DETECTION_LOADED:-}" ]] && return 0
_AIWS_DETECTION_LOADED=1

# Extrai a primeira versão no formato X.Y[.Z] de um texto
aiws_extract_version() {
    grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' <<<"$1" | head -n1
}

# Comparação semântica (numérica por componente; nunca lexicográfica).
# Retorna 0 se $1 >= $2.
aiws_version_ge() {
    local a="${1#v}" b="${2#v}" i
    local -a va vb
    IFS=. read -r -a va <<<"${a%%[-+]*}"
    IFS=. read -r -a vb <<<"${b%%[-+]*}"
    for i in 0 1 2; do
        local x="${va[i]:-0}" y="${vb[i]:-0}"
        [[ "$x" =~ ^[0-9]+$ ]] || x=0
        [[ "$y" =~ ^[0-9]+$ ]] || y=0
        if ((10#$x > 10#$y)); then return 0; fi
        if ((10#$x < 10#$y)); then return 1; fi
    done
    return 0
}

# Executa um comando de verificação (string simples, dividida em argv sem eval)
# com timeout e devolve a saída. Metacaracteres de shell não são interpretados.
aiws_probe() {
    local -a argv
    local i
    read -r -a argv <<<"$1"
    [[ ${#argv[@]} -eq 0 ]] && return 1
    for i in "${!argv[@]}"; do argv[i]="${argv[i]/#\~/$HOME}"; done
    aiws_has "${argv[0]}" || return 127
    timeout "${AIWS_PROBE_TIMEOUT:-15}" "${argv[@]}" 2>&1 </dev/null
}

# Gerenciador do Node.js ativo: nvm | asdf | mise | volta | fnm | system | none
aiws_node_manager() {
    local p
    p=$(command -v node 2>/dev/null) || { echo none; return; }
    p=$(readlink -f "$p" 2>/dev/null || echo "$p")
    case "$p" in
        */.nvm/versions/*|"${NVM_DIR:-/nonexistent}"/*) echo nvm ;;
        */.asdf/*) echo asdf ;;
        */mise/*) echo mise ;;
        */.volta/*) echo volta ;;
        */fnm*) echo fnm ;;
        /usr/*) echo system ;;
        *) echo other ;;
    esac
}

# ------------------------------------------------------------------------------
# Pré-requisitos. Resultado em arrays associativos globais:
#   AIWS_PREREQ_STATUS[name]  = ok | missing | incompatible | warn
#   AIWS_PREREQ_VERSION[name] = versão detectada
#   AIWS_PREREQ_NOTE[name]    = observação
# ------------------------------------------------------------------------------
declare -gA AIWS_PREREQ_STATUS=() AIWS_PREREQ_VERSION=() AIWS_PREREQ_NOTE=()
AIWS_PREREQ_ORDER=(git curl aws node npm python pip pipx uv)

_prereq_set() { AIWS_PREREQ_STATUS[$1]=$2; AIWS_PREREQ_VERSION[$1]=${3:-}; AIWS_PREREQ_NOTE[$1]=${4:-}; }

_prereq_simple() {
    local name="$1" cmd="$2" min="${3:-}" out ver
    if ! out=$(aiws_probe "$cmd"); then
        _prereq_set "$name" missing "" "comando '${cmd%% *}' não encontrado ou falhou"
        return
    fi
    ver=$(aiws_extract_version "$out")
    if [[ -n "$min" ]] && ! aiws_version_ge "$ver" "$min"; then
        _prereq_set "$name" incompatible "$ver" "requer >= $min"
    else
        _prereq_set "$name" ok "$ver" "$(command -v "${cmd%% *}")"
    fi
}

aiws_check_prereqs() {
    local py
    _prereq_simple git "git --version"
    _prereq_simple curl "curl --version"
    _prereq_simple aws "aws --version"
    _prereq_simple node "node --version" "${AIWS_MIN_NODE:-22.0.0}"
    if [[ "${AIWS_PREREQ_STATUS[node]}" != missing ]]; then
        local mgr; mgr=$(aiws_node_manager)
        AIWS_PREREQ_NOTE[node]+=" (gerenciador: $mgr)"
        if [[ "$mgr" != nvm ]]; then
            AIWS_PREREQ_NOTE[node]+=" — NVM não detectado no shell atual; o aiws não altera a versão do Node"
        fi
    fi
    _prereq_simple npm "npm --version"
    # Python: aceita `python` ou `python3`; pip sempre via `-m pip` do mesmo interpretador
    py=python; aiws_has python || py=python3
    _prereq_simple python "$py --version" "${AIWS_MIN_PYTHON:-3.10}"
    _prereq_simple pip "$py -m pip --version"
    _prereq_simple pipx "pipx --version"
    if [[ "${AIWS_PREREQ_STATUS[pipx]}" == ok ]]; then
        local pbin; pbin=$(pipx environment --value PIPX_BIN_DIR 2>/dev/null || true)
        if [[ -n "$pbin" && ":$PATH:" != *":$pbin:"* ]]; then
            AIWS_PREREQ_STATUS[pipx]=warn
            AIWS_PREREQ_NOTE[pipx]="PIPX_BIN_DIR ($pbin) fora do PATH — rode 'pipx ensurepath'"
        fi
    fi
    # uv é opcional globalmente, mas obrigatório para Spec Kit
    _prereq_simple uv "uv --version"
    [[ "${AIWS_PREREQ_STATUS[uv]}" == missing ]] && AIWS_PREREQ_STATUS[uv]=warn && AIWS_PREREQ_NOTE[uv]="opcional; necessário para Spec Kit ($(aiws_pkg_hint uv - uv))"
    # Diretório ~/.local/bin no PATH (instaladores de fornecedores usam esse destino)
    if [[ ":$PATH:" != *":$(aiws_bin_dir):"* ]]; then
        AIWS_PREREQ_STATUS[local-bin]=warn
        AIWS_PREREQ_NOTE[local-bin]="$(aiws_bin_dir) fora do PATH"
        AIWS_PREREQ_ORDER+=(local-bin)
    fi
    return 0
}

# Um pré-requisito está satisfeito? Aceita "node", "node>=22.5", "python>=3.11", "claude".
aiws_requirement_ok() {
    local req="$1" name min="" out ver
    name="${req%%>=*}"
    [[ "$req" == *">="* ]] && min="${req#*>=}"
    if [[ -n "${AIWS_PREREQ_STATUS[$name]+x}" ]]; then
        case "${AIWS_PREREQ_STATUS[$name]}" in ok|warn) ;; *) return 1 ;; esac
        [[ -z "$min" ]] && return 0
        aiws_version_ge "${AIWS_PREREQ_VERSION[$name]}" "$min"
        return
    fi
    # Requisito não-padrão: um comando qualquer (ex.: claude, rtk)
    aiws_has "$name" || return 1
    [[ -z "$min" ]] && return 0
    out=$(aiws_probe "$name --version") || return 1
    ver=$(aiws_extract_version "$out")
    aiws_version_ge "$ver" "$min"
}

aiws_print_prereqs() {
    local n st color
    log_section "Pré-requisitos"
    for n in "${AIWS_PREREQ_ORDER[@]}"; do
        st="${AIWS_PREREQ_STATUS[$n]:-?}"
        case "$st" in ok) color=$C_GREEN ;; warn) color=$C_YELLOW ;; *) color=$C_RED ;; esac
        printf '  %s%-13s%s %-10s %-10s %s\n' "$color" "[$st]" "$C_NC" "$n" "${AIWS_PREREQ_VERSION[$n]:-}" "${AIWS_PREREQ_NOTE[$n]:-}"
    done
}

# 0 se todos os obrigatórios estão ok/warn
aiws_prereqs_all_ok() {
    local n
    for n in git aws node npm python pip pipx; do
        case "${AIWS_PREREQ_STATUS[$n]:-missing}" in ok|warn) ;; *) return 1 ;; esac
    done
}
