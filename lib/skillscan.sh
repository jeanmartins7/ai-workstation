#!/usr/bin/env bash
# shellcheck shell=bash
# ==============================================================================
# aiws - triagem de skills antes da instalação (prompt injection e afins)
#
# Toda skill copiada pelo aiws (git_skill, asset de skill, instaladores custom)
# passa por integrations/skills/security/skill-guard/scripts/skill_scan.py antes
# de chegar ao diretório do agente. Política (AIWS_SKILL_SCAN):
#
#   review (padrão)  HIGH: mostra os achados e exige humano em TTY (--yes não
#                    basta; em --non-interactive a skill é pulada).
#                    MEDIUM: avisa e segue; o relatório completo fica salvo.
#   strict           MEDIUM também exige humano.
#   off              não varre (registra aviso).
#
# --strict do aiws equivale a AIWS_SKILL_SCAN=strict. Exceções revisadas ficam em
# config/skill-scan-allow.conf ("<skill> <regra> <arquivo>"); cada linha precisa
# de um comentário dizendo por que o achado é aceitável.
# ==============================================================================

[[ -n "${_AIWS_SKILLSCAN_LOADED:-}" ]] && return 0
_AIWS_SKILLSCAN_LOADED=1

: "${AIWS_SKILL_SCAN:=review}"

aiws_skill_scanner() { printf '%s' "$AIWS_ROOT/integrations/skills/security/skill-guard/scripts/skill_scan.py"; }

# aiws_skill_scan <diretório da skill> <nome>
# 0 = pode instalar; 2 = recusada (pular); 1 = erro na varredura (falha fechada)
aiws_skill_scan() {
    local dir="$1" name="$2" mode report rc
    mode=$AIWS_SKILL_SCAN
    [[ "$AIWS_STRICT" == 1 && "$mode" == review ]] && mode=strict
    if [[ "$mode" == off ]]; then
        log_warn "AIWS_SKILL_SCAN=off: skill $name instalada sem triagem"
        return 0
    fi
    # Em dry-run o diretório de origem pode nem ter sido baixado
    if [[ ! -d "$dir" ]]; then
        [[ "$AIWS_DRY_RUN" == 1 ]] && { log_debug "(dry-run) triagem de $name adiada"; return 0; }
        log_error "Triagem: diretório da skill $name ausente ($dir)"; return 1
    fi
    aiws_has python3 || { log_error "python3 ausente: sem triagem, a skill $name não é instalada"; return 1; }

    # Em dry-run nada é gravado no HOME: o relatório vai para um temporário
    if [[ "$AIWS_DRY_RUN" == 1 ]]; then
        report=$(mktemp) || return 1
    else
        report="$(aiws_state_dir)/skills/scan/$name.txt"
        mkdir -p "$(dirname "$report")" 2>/dev/null || report=$(mktemp)
    fi
    python3 -I "$(aiws_skill_scanner)" --name "$name" --allow "$AIWS_ROOT/config/skill-scan-allow.conf" "$dir" >"$report" 2>&1
    rc=$?
    _aiws_skill_scan_verdict "$name" "$report" "$rc" "$mode"; rc=$?
    [[ "$AIWS_DRY_RUN" == 1 ]] && rm -f "$report"
    return $rc
}

# Aplica a política ao resultado do scanner (0 ok, 2 recusada, 1 erro)
_aiws_skill_scan_verdict() {
    local name="$1" report="$2" rc="$3" mode="$4" summary
    summary=$(head -n1 "$report")
    case $rc in
        0)  log_debug "Triagem ok: $summary"; return 0 ;;
        1)  log_warn "Triagem da skill $name: achados MEDIUM, revise$([[ "$AIWS_DRY_RUN" == 1 ]] || printf ' (relatório: %s)' "$report")"
            log_warn "  ${summary#*: }"
            [[ "$mode" == strict ]] || return 0
            _aiws_skill_scan_show "$report" MEDIUM
            aiws_confirm "Instalar a skill $name mesmo com esses achados?" review && return 0
            log_warn "Skill $name recusada na triagem"; return 2 ;;
        2)  log_error "Triagem da skill $name: achados HIGH (possível prompt injection ou código malicioso)"
            _aiws_skill_scan_show "$report" HIGH
            [[ "$AIWS_DRY_RUN" == 1 ]] || log_info "Relatório completo: $report"
            aiws_confirm "Você revisou os achados e quer instalar a skill $name mesmo assim?" review && return 0
            log_warn "Skill $name recusada na triagem"; return 2 ;;
        *)  log_error "Falha na triagem da skill $name: $(tail -n1 "$report")"; return 1 ;;
    esac
}

# Mostra os achados do relatório a partir da severidade pedida
_aiws_skill_scan_show() {
    local report="$1" min="$2"
    awk -v min="$min" '
        /^  (HIGH|MEDIUM|LOW) / { show = ($1 == "HIGH" || (min == "MEDIUM" && $1 == "MEDIUM")) }
        /^\[/ { next }
        show { print }
    ' "$report" | head -n 40 >&2
}
