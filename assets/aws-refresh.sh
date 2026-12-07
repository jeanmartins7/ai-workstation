#!/usr/bin/env bash
# ==============================================================================
# aws-refresh — renova a sessão AWS IAM Identity Center (SSO) de um perfil.
#
#   aws-refresh [perfil]              # valida; se expirada, roda 'aws sso login'
#   eval "$(aws-refresh perfil --export)"   # também exporta credenciais temporárias
#   aws-refresh --list                # lista perfis
#
# Opções: --export  --no-browser  --force  --list  -h|--help
# Perfil padrão: $AWS_PROFILE, senão 'default'.
#
# Segurança: não grava credenciais em disco nem em logs. O --export apenas
# imprime 'export AWS_...' (via 'aws configure export-credentials') no stdout
# para o 'eval' do shell atual. Não instala nem configura a AWS CLI.
# ==============================================================================
set -euo pipefail

PROFILE="${AWS_PROFILE:-default}"
EXPORT=0
FORCE=0
declare -a LOGIN_ARGS=()

msg() { printf 'aws-refresh: %s\n' "$*" >&2; }
usage() { sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//' >&2; }

LIST=0
for arg in "$@"; do
    case "$arg" in
        -h|--help) usage; exit 0 ;;
        --list) LIST=1 ;;
        --export) EXPORT=1 ;;
        --force) FORCE=1 ;;
        --no-browser) LOGIN_ARGS+=(--no-browser) ;;
        -*) msg "opção desconhecida: $arg"; exit 2 ;;
        *) PROFILE="$arg" ;;
    esac
done

command -v aws >/dev/null 2>&1 || { msg "AWS CLI ('aws') não encontrada no PATH"; exit 127; }
[[ "$LIST" == 1 ]] && { aws configure list-profiles; exit 0; }

if ! grep -qxF "$PROFILE" < <(aws configure list-profiles 2>/dev/null); then
    msg "perfil '$PROFILE' não existe em ~/.aws/config (veja --list ou 'aws configure sso')"
    exit 1
fi

is_sso() {
    [[ -n "$(aws configure get sso_session --profile "$PROFILE" 2>/dev/null)" ||
       -n "$(aws configure get sso_start_url --profile "$PROFILE" 2>/dev/null)" ]]
}

session_ok() { aws sts get-caller-identity --profile "$PROFILE" --output text --query Arn >/dev/null 2>&1; }

if [[ "$FORCE" == 0 ]] && session_ok; then
    msg "sessão válida para '$PROFILE'"
else
    is_sso || { msg "perfil '$PROFILE' não usa SSO e as credenciais não são válidas; nada a renovar automaticamente"; exit 1; }
    msg "renovando sessão SSO de '$PROFILE'..."
    aws sso login --profile "$PROFILE" "${LOGIN_ARGS[@]}" >&2
    session_ok || { msg "login concluído, mas 'sts get-caller-identity' ainda falha"; exit 1; }
    msg "sessão renovada: $(aws sts get-caller-identity --profile "$PROFILE" --output text --query Arn 2>/dev/null)"
fi

if [[ "$EXPORT" == 1 ]]; then
    aws configure export-credentials --profile "$PROFILE" --format env
    printf 'export AWS_PROFILE=%q\n' "$PROFILE"
fi
