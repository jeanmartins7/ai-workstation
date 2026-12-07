#!/usr/bin/env bash
# shellcheck shell=bash
# ==============================================================================
# aiws - listagem, resumo de execução e relatório Markdown
# ==============================================================================

[[ -n "${_AIWS_REPORTING_LOADED:-}" ]] && return 0
_AIWS_REPORTING_LOADED=1

# Tabela de ferramentas. $1 = 1 para consultar versões disponíveis (rede).
aiws_print_list() {
    local remote="${1:-0}" id st ver avail cat last=""
    shift || true
    # shellcheck disable=SC2190 # 'ids' é indexado; o SC confunde com um homônimo associativo
    local -a ids=("$@")
    # shellcheck disable=SC2190
    ((${#ids[@]})) || ids=("${AIWS_TOOL_IDS[@]}")
    aiws_detect_parallel "${ids[@]}"
    printf '%s%-22s %-13s %-13s %-14s %-12s %-12s %s%s\n' "$C_BOLD" ID ESTADO MÉTODO INSTALADA DISPONÍVEL PRIORIDADE "ARCH" "$C_NC"
    for id in "${ids[@]}"; do
        cat=${AIWS_T[$id.category]:-}
        [[ "$cat" != "$last" ]] && { printf '%s[%s]%s\n' "$C_CYAN" "$cat" "$C_NC"; last=$cat; }
        if aiws_tool_detect "$id"; then
            if [[ "$AIWS_DET_HOW" == externo:* ]]; then st=$(printf '%s%-12s%s' "$C_YELLOW" externo "$C_NC")
            else st=$(printf '%s%-12s%s' "$C_GREEN" instalado "$C_NC"); fi
            ver="${AIWS_DET_VER:--}"
        else
            st=$(printf '%s%-12s%s' "$C_DIM" ausente "$C_NC"); ver="-"
        fi
        [[ "${AIWS_T[$id.status]:-}" == deprecated ]] && st=$(printf '%s%-12s%s' "$C_RED" obsoleto "$C_NC")
        avail="-"; [[ "$remote" == 1 ]] && avail=$(aiws_tool_available "$id"); avail="${avail:--}"
        printf '%-22s %s  %-13s %-14s %-12s %-12s %s\n' "$id" "$st" "${AIWS_T[$id.method]:-}" "${ver:0:14}" "${avail:0:12}" \
            "${AIWS_T[$id.priority]:-}" "${AIWS_T[$id.arch_support]:-}"
    done
}

# Perfis do catálogo com o estado de instalação, na ordem de AIWS_PROFILES.
#   instalado = todas as ferramentas detectadas · parcial = algumas · disponível = nenhuma
# 'full' é virtual: conta todas as ferramentas elegíveis.
aiws_print_profiles() {
    local id p n inst st color
    local -A total=() have=() ids=()
    for p in "${AIWS_PROFILES[@]}"; do total[$p]=0; have[$p]=0; done
    for id in "${AIWS_TOOL_IDS[@]}"; do
        aiws_tool_eligible "$id" && { total[full]=$((total[full] + 1)); ids[$id]=1; }
        for p in ${AIWS_T[$id.profiles]:+${AIWS_T[$id.profiles]//,/ }}; do
            [[ -n "${total[$p]+x}" && "$p" != full ]] || continue
            total[$p]=$((total[$p] + 1)); ids[$id]=1
        done
    done
    ((${#ids[@]})) || { log_info "Nenhuma ferramenta no catálogo."; return 0; }
    aiws_detect_parallel "${!ids[@]}"
    for id in "${!ids[@]}"; do
        aiws_tool_detect "$id" || continue
        aiws_tool_eligible "$id" && have[full]=$((have[full] + 1))
        for p in ${AIWS_T[$id.profiles]:+${AIWS_T[$id.profiles]//,/ }}; do
            [[ -n "${have[$p]+x}" && "$p" != full ]] && have[$p]=$((have[$p] + 1))
        done
    done
    printf '%s%-10s %-12s %-10s %s%s\n' "$C_BOLD" PERFIL ESTADO INSTALADAS DESCRIÇÃO "$C_NC"
    for p in "${AIWS_PROFILES[@]}"; do
        n=${total[$p]}; inst=${have[$p]}
        ((n)) || continue
        if ((inst == n)); then color=$C_GREEN st=instalado
        elif ((inst > 0)); then color=$C_YELLOW st=parcial
        else color=$C_DIM st=disponível; fi
        # padding por caracteres (printf conta bytes e desalinha 'disponível')
        printf '%-10s %s%s%*s%s %-10s %s\n' "$p" "$color" "$st" $((12 - ${#st})) '' "$C_NC" "$inst/$n" \
            "${AIWS_PROFILE_DESC[$p]:-}"
    done
    printf '\nInstale com: aiws install --profile <perfil>[,<perfil>]  ·  detalhe: aiws list --profile <perfil>\n'
}

aiws_print_summary() {
    local id
    ((${#AIWS_RESULT[@]})) || return 0
    log_section "Resumo"
    for id in "${!AIWS_RESULT[@]}"; do
        printf '  %-22s %-9s %s\n' "$id" "${AIWS_RESULT[$id]}" "${AIWS_RESULT_MSG[$id]:-}"
    done | sort -k2,2 -k1,1
    if [[ -n "$AIWS_LOG_FILE" ]]; then log_info "Log: $AIWS_LOG_FILE"; fi
}

# 0 se nenhum resultado for 'failed'
aiws_results_ok() {
    local id
    for id in "${!AIWS_RESULT[@]}"; do [[ "${AIWS_RESULT[$id]}" == failed ]] && return 1; done
    return 0
}

_md_escape() { sed 's/|/\\|/g' <<<"$1"; }

# Relatório completo em Markdown. $1 = arquivo de saída.
aiws_write_report() {
    local out="$1" id n
    {
        echo "# Relatório aiws — $(date '+%Y-%m-%d %H:%M')"
        echo
        echo "- Host: \`$(uname -n)\` · Kernel: \`$(uname -r)\` · Arch: \`$(uname -m)\`"
        echo "- Sistema: $(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-desconhecido}")"
        echo "- Família: \`$(aiws_distro)\` · Pacotes: \`$(pkg_manager_name)\` · Gerenciador do Node: \`$(aiws_node_manager)\`$([[ "$(aiws_distro)" == arch ]] && echo " · AUR helper: \`$(_aur_helper || echo nenhum)\`")"
        echo
        echo "## Pré-requisitos"
        echo
        echo "| Item | Estado | Versão | Observação |"
        echo "|---|---|---|---|"
        for n in "${AIWS_PREREQ_ORDER[@]}"; do
            echo "| $n | ${AIWS_PREREQ_STATUS[$n]:-?} | ${AIWS_PREREQ_VERSION[$n]:-} | $(_md_escape "${AIWS_PREREQ_NOTE[$n]:-}") |"
        done
        echo
        echo "## Ferramentas"
        echo
        echo "| ID | Categoria | Tipo | Método | Estado | Instalada | Disponível | Prioridade | Suporte Arch | Auth | Bloqueio |"
        echo "|---|---|---|---|---|---|---|---|---|---|---|"
        aiws_detect_parallel "${AIWS_TOOL_IDS[@]}"
        for id in "${AIWS_TOOL_IDS[@]}"; do
            local st="ausente" ver="" avail why=""
            if aiws_tool_detect "$id"; then st="$AIWS_DET_HOW"; ver="$AIWS_DET_VER"; fi
            avail=$(aiws_tool_available "$id")
            why=$(aiws_tool_blocked "$id") || why=""
            echo "| $id | ${AIWS_T[$id.category]:-} | ${AIWS_T[$id.kind]:-} | ${AIWS_T[$id.method]:-} | $(_md_escape "$st") | $ver | $avail | ${AIWS_T[$id.priority]:-} | ${AIWS_T[$id.arch_support]:-} | ${AIWS_T[$id.auth]:-no} | $(_md_escape "$why") |"
        done
        echo
        aiws_discovery_markdown
        echo
        echo "## Limitações registradas"
        echo
        for id in "${AIWS_TOOL_IDS[@]}"; do
            [[ -n "${AIWS_T[$id.notes]:-}" ]] && echo "- **$id**: ${AIWS_T[$id.notes]:-}"
        done
        echo
        echo "## Histórico de instalações gerenciadas"
        echo
        if [[ -s "$(aiws_state_dir)/installs.tsv" ]]; then
            echo '```'; tail -n 30 "$(aiws_state_dir)/installs.tsv"; echo '```'
        else
            echo "_Nenhuma instalação registrada pelo aiws._"
        fi
    } >"$out"
}
