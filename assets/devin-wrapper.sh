#!/usr/bin/env bash
# aiws-devin-wrapper — instalado por 'aiws install devin-cli' como ~/.local/bin/devin
# Encaminha para a versão ativa do Devin CLI extraída pelo aiws.
# Para trocar de versão: ln -sfn <versão> ~/.local/share/aiws/devin/current
set -euo pipefail

DEVIN_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/aiws/devin"
BIN="$DEVIN_HOME/current/bin/devin"

if [[ ! -x "$BIN" ]]; then
    echo "devin: binário não encontrado em $BIN" >&2
    echo "devin: execute 'aiws install devin-cli' (ou 'aiws doctor')" >&2
    exit 127
fi

exec "$BIN" "$@"
