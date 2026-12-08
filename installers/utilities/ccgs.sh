#!/usr/bin/env bash
# ==============================================================================
# Claude Code Game Studios (Donchitos/Claude-Code-Game-Studios)
#
# É um template de projeto, não um plugin global: agentes, skills, hooks e
# settings.json vivem no .claude/ de cada jogo. Copiá-lo para ~/.claude
# aplicaria o estúdio a todas as sessões, então o aiws só:
#   1. mantém um espelho git em ~/.local/share/aiws/ccgs, na release auditada;
#   2. instala ~/.local/bin/ccgs-new, que cria projetos a partir do espelho.
#
# Ações: installed | available | install | update
# ==============================================================================

set -uo pipefail

AIWS_ROOT="${AIWS_ROOT:-$(cd "$(dirname "$(readlink -f "$0")")/../.." && pwd)}"
# shellcheck source=../../lib/common.sh
source "$AIWS_ROOT/lib/common.sh"

REPO_URL="https://github.com/Donchitos/Claude-Code-Game-Studios.git"
# Release auditada com a skill-guard (docs/security.md). Para atualizar, revise o
# diff entre o commit antigo e o novo e troque as duas linhas juntas.
PINNED_TAG="v1.3.0"
PINNED_REF="abc0de79d6ceb0b5d7aa693945849b3937afbe6a"
MIRROR="$(aiws_data_dir)/ccgs"
CMD_SRC="$AIWS_ROOT/assets/ccgs-new.sh"
CMD_DST="$(aiws_bin_dir)/ccgs-new"

installed() {
    [[ -d "$MIRROR/.git" && -x "$CMD_DST" ]] || return 1
    git -C "$MIRROR" describe --tags --exact-match 2>/dev/null || git -C "$MIRROR" rev-parse --short HEAD
}

# Release fixada (auditada), não a última publicada
available() {
    echo "$PINNED_TAG"
}

do_install() {
    aiws_has git || { log_error "git não encontrado no PATH"; return 1; }
    local tag="$PINNED_TAG"

    if [[ -d "$MIRROR/.git" ]]; then
        aiws_run git -C "$MIRROR" fetch --quiet --tags --force origin || return 1
    else
        aiws_run mkdir -p "$(dirname "$MIRROR")" || return 1
        aiws_run git clone --quiet "$REPO_URL" "$MIRROR" || return 1
    fi
    # A tag precisa apontar para o commit auditado: uma tag movida no upstream não passa.
    # Em dry-run o clone não acontece, então não há o que verificar.
    if [[ "${AIWS_DRY_RUN:-0}" != 1 ]]; then
        local got
        got=$(git -C "$MIRROR" rev-parse --verify --quiet "refs/tags/$tag^{commit}")
        if [[ "$got" != "$PINNED_REF" ]]; then
            log_error "A tag $tag aponta para ${got:-nada}, não para o commit auditado $PINNED_REF"
            return 1
        fi
    fi
    aiws_run git -C "$MIRROR" -c advice.detachedHead=false checkout --quiet --force "$PINNED_REF" || return 1

    if [[ -e "$CMD_DST" ]] && ! cmp -s "$CMD_SRC" "$CMD_DST"; then
        log_warn "$CMD_DST existe e difere do asset do aiws."
        aiws_confirm "Substituir $CMD_DST (um backup será criado antes)?" review || return 2
        aiws_backup_path "$CMD_DST"
    fi
    aiws_run mkdir -p "$(dirname "$CMD_DST")" || return 1
    aiws_run install -m 0755 "$CMD_SRC" "$CMD_DST" || return 1

    log_ok "Claude Code Game Studios $tag espelhado em $MIRROR"
    log_info "Novo jogo: 'ccgs-new meu-jogo && cd meu-jogo && claude' e rode /start. Projetos existentes: veja UPGRADING.md."
    aiws_has python3 || log_warn "python3 ausente: skills e hooks do template caem nos padrões do project.yaml"
    aiws_has jq || log_warn "jq ausente (recomendado): os hooks perdem validação — sudo pacman -S jq"
}

case "${1:-}" in
    installed) installed ;;
    available) available ;;
    install|update) do_install ;;
    *) echo "uso: $0 installed|available|install|update" >&2; exit 2 ;;
esac
