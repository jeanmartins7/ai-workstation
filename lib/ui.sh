#!/usr/bin/env bash
# shellcheck shell=bash
# ==============================================================================
# aiws - seleção interativa por caixas de marcação (checkbox) no terminal.
#
# 'aiws install' com várias ferramentas abre dois menus em vez de perguntar
# s/N uma a uma:
#   1. Ferramentas: uma linha por ferramenta (as variantes de cada agente
#      ficam agrupadas). A primeira linha marca/desmarca tudo.
#   2. Provedores: para quais agentes (Claude Code, Codex, OpenCode,
#      Antigravity) instalar as skills, agentes e plugins escolhidos. A
#      primeira linha marca/desmarca todos.
# Marcar um item no menu conta como a confirmação humana das etapas que
# alteram configuração pessoal (modifies_config). Revisões de AUR e a
# substituição de arquivos já existentes continuam perguntando.
#
# Teclas: ↑/↓ ou k/j movem, Espaço marca, a marca/desmarca tudo, PgUp/PgDn
# rolam, Enter confirma, q ou Esc cancela.
# AIWS_MENU_IN / AIWS_MENU_OUT trocam o terminal (testes).
# ==============================================================================

[[ -n "${_AIWS_UI_LOADED:-}" ]] && return 0
_AIWS_UI_LOADED=1

# Ferramentas que são "provedores": ids no catálogo -> rótulo no menu
AIWS_PROVIDER_IDS=(claude-code codex opencode antigravity-cli)
declare -gA AIWS_PROVIDER_LABEL=(
    [claude-code]="Claude Code" [codex]="Codex" [opencode]="OpenCode" [antigravity-cli]="Antigravity"
)

# Provedor de um complemento (skill, agente, plugin): o agente de que ele depende.
# Vazio para os próprios agentes e para ferramentas que não pertencem a um.
aiws_tool_provider() {
    local id="$1" d p
    for p in "${AIWS_PROVIDER_IDS[@]}"; do [[ "$id" == "$p" ]] && return 0; done
    for d in ${AIWS_T[$id.depends]:+${AIWS_T[$id.depends]//,/ }}; do
        for p in "${AIWS_PROVIDER_IDS[@]}"; do
            [[ "$d" == "$p" ]] && { printf '%s' "$p"; return 0; }
        done
    done
}

# Chave que agrupa as variantes de uma ferramenta por agente:
# backend-dr-jskill-claude e backend-dr-jskill-codex -> backend-dr-jskill;
# claude-skill-writes e codex-skill-writes -> skill-writes.
aiws_tool_group() {
    local id="$1"
    if [[ -z "$(aiws_tool_provider "$id")" ]]; then printf '%s' "$id"; return 0; fi
    if [[ "$id" =~ ^(.+)-(claude|codex|opencode|agy|antigravity)$ ]]; then printf '%s' "${BASH_REMATCH[1]}"
    elif [[ "$id" =~ ^(claude|codex|opencode|agy|antigravity)-(.+)$ ]]; then printf '%s' "${BASH_REMATCH[2]}"
    else printf '%s' "$id"; fi
}

# Nome da ferramenta sem o agente: "dr-jskill → Codex (skill backend)" -> "dr-jskill";
# "Skill writes para Codex" -> "Skill writes".
aiws_tool_group_label() {
    local id="$1" n
    n=${AIWS_T[$id.name]:-"$id"}
    [[ -z "$(aiws_tool_provider "$id")" ]] && { printf '%s' "$n"; return 0; }
    n="${n%% → *}"
    n=$(sed -E 's/ (para|no|na) (Claude Code|Codex|OpenCode|Antigravity( CLI)?)\b.*$//' <<<"$n")
    printf '%s' "$n"
}

# aiws_checklist <título> <var-resultado> <rótulo>...
# Mostra os rótulos com caixas (todas marcadas) e uma primeira linha "Selecionar tudo".
# Grava em <var-resultado> (array) os índices (0-based) marcados. Retorna 1 se cancelado.
aiws_checklist() {
    local title="$1"
    local -n __aiws_out="$2"
    shift 2
    local -a labels=("$@") sel=()
    local n=${#labels[@]} total cur=0 top=0 h rows drawn=0 i key rest marked all box line
    local out="${AIWS_MENU_OUT:-/dev/tty}"
    # Um só descritor para toda a execução: os dois menus leem em sequência
    # (reabrir um arquivo de teclas voltaria ao início).
    if [[ -z "${AIWS_MENU_FD:-}" ]]; then
        exec {AIWS_MENU_FD}<"${AIWS_MENU_IN:-/dev/tty}" || return 1
    fi
    total=$((n + 1))
    for ((i = 0; i < n; i++)); do sel[i]=1; done
    rows=$(stty size <"${AIWS_MENU_IN:-/dev/tty}" 2>/dev/null | cut -d' ' -f1)
    [[ "$rows" =~ ^[0-9]+$ ]] || rows=24
    h=$((rows - 6)); ((h < 5)) && h=5; ((h > total)) && h=$total

    _aiws_checklist_draw() {
        marked=0
        for ((i = 0; i < n; i++)); do ((sel[i])) && marked=$((marked + 1)); done
        ((drawn)) && printf '\033[%dA' "$drawn" >"$out"
        printf '\033[J' >"$out"
        printf '%s%s%s  %s(%d de %d marcados)%s\n' "$C_BOLD" "$title" "$C_NC" "$C_DIM" "$marked" "$n" "$C_NC" >"$out"
        for ((i = top; i < top + h && i < total; i++)); do
            if ((i == 0)); then
                if ((marked == n)); then box='[x]'; elif ((marked)); then box='[-]'; else box='[ ]'; fi
                line="$box Selecionar tudo"
            else
                if ((sel[i - 1])); then box='[x]'; else box='[ ]'; fi
                line="$box ${labels[i - 1]}"
            fi
            if ((i == cur)); then printf '%s> %s%s\n' "$C_CYAN$C_BOLD" "$line" "$C_NC" >"$out"
            else printf '  %s\n' "$line" >"$out"; fi
        done
        printf '%s↑/↓ mover · Espaço marcar · a tudo · Enter confirmar · q cancelar%s\n' "$C_DIM" "$C_NC" >"$out"
        drawn=$((h + 2))
    }

    _aiws_checklist_toggle() {
        local j
        if ((cur == 0)); then
            all=1; for ((j = 0; j < n; j++)); do ((sel[j])) || all=0; done
            for ((j = 0; j < n; j++)); do sel[j]=$((1 - all)); done
        else
            sel[cur - 1]=$((1 - sel[cur - 1]))
        fi
    }

    printf '\033[?25l' >"$out"
    trap 'printf "\033[?25h" >"'"$out"'"; exit 130' INT TERM
    local rc=0
    while :; do
        _aiws_checklist_draw
        IFS= read -rsn1 key <&"$AIWS_MENU_FD" || { rc=1; break; }
        if [[ "$key" == $'\e' ]]; then
            rest=""; IFS= read -rsn2 -t 0.05 rest <&"$AIWS_MENU_FD" || true
            case "$rest" in
                '[A'|'OA') key=up ;;
                '[B'|'OB') key=down ;;
                '[5'|'[6') IFS= read -rsn1 -t 0.05 _ <&"$AIWS_MENU_FD" || true; [[ "$rest" == '[5' ]] && key=pgup || key=pgdn ;;
                '') key=quit ;;
                *) key=ignore ;;
            esac
        fi
        case "$key" in
            up|k) ((cur > 0)) && cur=$((cur - 1)) ;;
            down|j) ((cur < total - 1)) && cur=$((cur + 1)) ;;
            pgup) cur=$((cur - h)); ((cur < 0)) && cur=0 ;;
            pgdn) cur=$((cur + h)); ((cur > total - 1)) && cur=$((total - 1)) ;;
            ' ') _aiws_checklist_toggle ;;
            a|A) local svcur=$cur; cur=0; _aiws_checklist_toggle; cur=$svcur ;;
            ''|$'\n'|$'\r') break ;;
            q|Q|quit) rc=1; break ;;
        esac
        ((cur < top)) && top=$cur
        ((cur >= top + h)) && top=$((cur - h + 1))
    done
    trap - INT TERM
    printf '\033[?25h' >"$out"
    unset -f _aiws_checklist_draw _aiws_checklist_toggle
    ((rc)) && return 1
    __aiws_out=()
    for ((i = 0; i < n; i++)); do ((sel[i])) && __aiws_out+=("$i"); done
    return 0
}

# aiws_menu_select <var-resultado> <id>...
# Menus de ferramentas e de provedores; grava em <var-resultado> os ids escolhidos,
# na ordem original. Retorna 1 se o usuário cancelar.
aiws_menu_select() {
    local -n __aiws_sel="$1"
    shift
    local -a _m_ids=("$@") groups=() glabels=() provs=() plabels=() picked=()
    declare -A gseen=() gpick=() ppick=() gcount=() prov_of=() group_of=()
    local id g p i label

    for id in "${_m_ids[@]}"; do
        p=$(aiws_tool_provider "$id"); prov_of[$id]=$p
        if [[ -n "$p" ]]; then g=$(aiws_tool_group "$id"); else g=$id; fi
        group_of[$id]=$g
        gcount[$g]=$((${gcount[$g]:-0} + 1))
        [[ -n "${gseen[$g]:-}" ]] && continue
        gseen[$g]=1; groups+=("$g"); glabels+=("$(aiws_tool_group_label "$id")")
    done
    for ((i = 0; i < ${#groups[@]}; i++)); do
        g=${groups[i]}
        ((${gcount[$g]} > 1)) && glabels[i]+=" ${C_DIM}(${gcount[$g]} agentes)${C_NC}"
    done

    if ((${#groups[@]} > 1)); then
        aiws_checklist "Ferramentas a instalar" picked "${glabels[@]}" || return 1
        for i in "${picked[@]}"; do gpick[${groups[i]}]=1; done
    else
        for g in "${groups[@]}"; do gpick[$g]=1; done
    fi

    # Só os provedores das ferramentas marcadas
    for id in "${_m_ids[@]}"; do
        [[ -n "${gpick[${group_of[$id]}]:-}" ]] || continue
        p=${prov_of[$id]}
        [[ -n "$p" ]] || continue
        local known=0
        for label in "${provs[@]}"; do [[ "$label" == "$p" ]] && known=1; done
        ((known)) || provs+=("$p")
    done
    if ((${#provs[@]} > 1)); then
        # ordem fixa: Claude Code, Codex, OpenCode, Antigravity
        local -a ordered=()
        for p in "${AIWS_PROVIDER_IDS[@]}"; do
            for label in "${provs[@]}"; do [[ "$label" == "$p" ]] && ordered+=("$p"); done
        done
        provs=("${ordered[@]}")
        for p in "${provs[@]}"; do plabels+=("${AIWS_PROVIDER_LABEL[$p]}"); done
        aiws_checklist "Instalar para quais provedores?" picked "${plabels[@]}" || return 1
        for i in "${picked[@]}"; do ppick[${provs[i]}]=1; done
    else
        for p in "${provs[@]}"; do ppick[$p]=1; done
    fi

    __aiws_sel=()
    for id in "${_m_ids[@]}"; do
        [[ -n "${gpick[${group_of[$id]}]:-}" ]] || continue
        p=${prov_of[$id]}
        [[ -z "$p" || -n "${ppick[$p]:-}" ]] || continue
        __aiws_sel+=("$id")
    done
    return 0
}
