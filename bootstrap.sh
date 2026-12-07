#!/usr/bin/env bash
# ==============================================================================
# bootstrap.sh — primeiro passo da AI Workstation
#
#   ./bootstrap.sh            # link ~/.local/bin/aiws + preflight + próximos passos
#   ./bootstrap.sh --dry-run  # só mostra o que faria
#
# Não instala ferramentas. Para isso use 'aiws install ...'.
# ==============================================================================
set -uo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
# shellcheck source=lib/common.sh
source "$ROOT/lib/common.sh"
AIWS_ROOT="$ROOT"
# shellcheck source=lib/distro.sh
source "$ROOT/lib/distro.sh"

[[ "${1:-}" == --dry-run ]] && AIWS_DRY_RUN=1
[[ "$EUID" -eq 0 ]] && die "Não execute como root."
if aiws_distro_supported; then
    log_info "Distro: $(aiws_distro_pretty) (família: $(aiws_distro))"
else
    log_warn "Distro não reconhecida ($(aiws_distro_pretty)): pacotes do sistema ficam indisponíveis; npm, pipx, uv e skills funcionam."
fi

LINK="$(aiws_bin_dir)/aiws"
log_section "Comando aiws"
if [[ -L "$LINK" && "$(readlink -f "$LINK")" == "$ROOT/bin/aiws" ]]; then
    log_ok "$LINK já aponta para este repositório."
elif [[ -e "$LINK" || -L "$LINK" ]]; then
    log_warn "$LINK já existe e aponta para outro lugar: $(readlink -f "$LINK" 2>/dev/null || echo '?')"
    log_warn "Não será alterado. Use '$ROOT/bin/aiws' diretamente ou remova o link existente."
else
    aiws_run mkdir -p "$(aiws_bin_dir)"
    aiws_run ln -s "$ROOT/bin/aiws" "$LINK"
    [[ "$AIWS_DRY_RUN" == 1 ]] || log_ok "Link criado: $LINK -> $ROOT/bin/aiws"
fi
[[ ":$PATH:" == *":$(aiws_bin_dir):"* ]] ||
    log_warn "$(aiws_bin_dir) não está no PATH. Adicione ao seu shell rc: export PATH=\"\$HOME/.local/bin:\$PATH\""

"$ROOT/bin/aiws" preflight

cat <<EOF

Próximos passos:
  aiws list                               # catálogo e estado atual
  aiws install --profile core --dry-run   # plano do perfil essencial
  aiws install --profile core             # instala (confirma cada etapa sensível)
  aiws doctor                             # diagnóstico
EOF
