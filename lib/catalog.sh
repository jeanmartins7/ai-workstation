#!/usr/bin/env bash
# shellcheck shell=bash
# ==============================================================================
# aiws - catálogo declarativo de ferramentas (formato INI, sem eval)
#
#   [tool-id]
#   key = value
#
# Arquivos lidos, nesta ordem (ids repetidos: o último vence, com aviso):
#   config/tools.ini, config/tools.d/*.ini, ~/.config/aiws/tools.d/*.ini
# ==============================================================================

[[ -n "${_AIWS_CATALOG_LOADED:-}" ]] && return 0
_AIWS_CATALOG_LOADED=1

declare -gA AIWS_T=()
declare -ga AIWS_TOOL_IDS=()

AIWS_REQUIRED_KEYS=(name description category kind method source verify priority arch_support)
AIWS_METHODS=(system npm pipx uv_tool vendor_script custom claude_plugin codex_plugin agy_plugin claude_mcp agy_mcp git_skill git_agent asset manual)
# Métodos antigos, só do Arch: convertidos para 'system' ao carregar (ver _catalog_legacy_methods)
AIWS_LEGACY_METHODS=(pacman aur arch)
AIWS_KINDS=(cli ide extension plugin sdk utility skill agent)
AIWS_PRIORITIES=(required recommended optional)

# Perfis: grupos coesos por domínio. 'full' é virtual (todas as elegíveis, igual a
# --all) e não deve aparecer na chave 'profiles' das entradas.
AIWS_PROFILES=(core ia ide backend golang rust frontend mobile devops security proxmox writes science models-3d gamedev proxy full)
declare -gA AIWS_PROFILE_DESC=(
    [core]="base mínima: Claude Code, Codex, Spec Kit, RTK, context-mode, gh, EGM, skill aiws"
    [ia]="agentes CLI e extensões de agente (memória, contexto, economia de tokens)"
    [ide]="editores: Code-OSS, Cursor, Antigravity, Zed, Kiro"
    [backend]="toolchain Node/TypeScript + skills e subagentes Java/Spring Boot (arquitetura, testes, segurança)"
    [golang]="backend Go: toolchain (go, gopls, golangci-lint, delve, govulncheck), MCP do gopls, skills e subagentes Go"
    [rust]="Rust: toolchain (rust, rust-analyzer, cargo-nextest/audit/deny/llvm-cov), MCP Beautiful Rust (remoto, opcional), skills e subagentes Rust"
    [frontend]="MCPs e skills de UI (shadcn, 21st, frontend-design, Chrome DevTools, Playwright, d3, slides)"
    [mobile]="skills oficiais do Expo (React Native, EAS) nos 4 agentes"
    [devops]="skills DevOps (IaC, Kubernetes, CI/CD, observabilidade, custos AWS) + aws-refresh"
    [security]="skills de AppSec (Trail of Bits: Semgrep, CodeQL, variantes, supply chain) e ffuf"
    [proxmox]="skills Proxmox (subconjunto de devops)"
    [writes]="skill de escrita de ficção nos 4 agentes"
    [science]="análise de dados e escrita científica (EDA, estatística, scikit-learn, gráficos)"
    [models-3d]="modelagem 3D headless para agentes: skill e MCP do Sculta (CAD, malhas, export .glb/.step/.stl)"
    [gamedev]="estúdio de jogos (CCGS) e skills de Blender/3D"
    [proxy]="Px: proxy corporativo NTLM/Kerberos"
    [full]="tudo que é elegível (exclui 'manual' e obsoletas)"
)
# Nomes antigos aceitos em --profile, com aviso
declare -gA AIWS_PROFILE_ALIASES=([agents]=ia)

# Normaliza uma lista de perfis separada por vírgulas; morre em perfil desconhecido.
aiws_profiles_resolve() {
    local p out=""
    for p in $(tr ',' ' ' <<<"$1"); do
        if [[ -n "${AIWS_PROFILE_ALIASES[$p]+x}" ]]; then
            log_warn "Perfil '$p' foi renomeado para '${AIWS_PROFILE_ALIASES[$p]}'."
            p="${AIWS_PROFILE_ALIASES[$p]}"
        fi
        _in_list "$p" "${AIWS_PROFILES[@]}" || die "Perfil desconhecido: $p (perfis: ${AIWS_PROFILES[*]}; veja 'aiws list profile')"
        out+="$p,"
    done
    printf '%s' "${out%,}"
}

# 0 se a entrada é elegível para --all/--profile full
aiws_tool_eligible() {
    [[ "${AIWS_T[$1.method]:-}" != manual && "${AIWS_T[$1.status]:-}" != deprecated ]] || return 1
    # Pacote do sistema sem pacote para esta distro: fica de fora de --all/--profile
    [[ "${AIWS_T[$1.method]:-}" != system ]] || aiws_system_has_pkg "$1"
}

# Lê um arquivo INI e preenche AIWS_T / AIWS_TOOL_IDS
aiws_catalog_load_file() {
    local file="$1" line section="" key val lineno=0
    [[ -r "$file" ]] || return 0
    while IFS= read -r line || [[ -n "$line" ]]; do
        lineno=$((lineno + 1))
        line="${line%$'\r'}"
        # comentários e linhas vazias
        [[ "$line" =~ ^[[:space:]]*([#\;].*)?$ ]] && continue
        if [[ "$line" =~ ^\[([a-z0-9][a-z0-9._-]*)\][[:space:]]*$ ]]; then
            section="${BASH_REMATCH[1]}"
            if [[ -n "${AIWS_T[$section.name]+x}" ]]; then
                log_warn "catálogo: '$section' redefinido em $file:$lineno (sobrescreve definição anterior)"
                local k
                for k in "${!AIWS_T[@]}"; do [[ "$k" == "$section."* ]] && unset 'AIWS_T[$k]'; done
            else
                AIWS_TOOL_IDS+=("$section")
            fi
            AIWS_T[$section._file]="$file"
            continue
        fi
        if [[ "$line" =~ ^[[:space:]]*([a-z_]+)[[:space:]]*=[[:space:]]*(.*)$ ]]; then
            [[ -z "$section" ]] && { log_warn "catálogo: chave fora de seção em $file:$lineno"; continue; }
            key="${BASH_REMATCH[1]}"; val="${BASH_REMATCH[2]}"
            val="${val%"${val##*[![:space:]]}"}"   # trim à direita
            AIWS_T[$section.$key]="$val"
            continue
        fi
        log_warn "catálogo: linha inválida ignorada em $file:$lineno"
    done <"$file"
}

aiws_catalog_load() {
    local root="$1" f user_dir
    AIWS_T=(); AIWS_TOOL_IDS=()
    aiws_catalog_load_file "$root/config/tools.ini"
    for f in "$root"/config/tools.d/*.ini; do [[ -e "$f" ]] && aiws_catalog_load_file "$f"; done
    user_dir="${XDG_CONFIG_HOME:-$(aiws_real_home)/.config}/aiws/tools.d"
    for f in "$user_dir"/*.ini; do [[ -e "$f" ]] && aiws_catalog_load_file "$f"; done
    _catalog_legacy_methods
    return 0
}

# Drop-ins antigos (method = pacman | aur | arch + package) viram 'system':
#   pacman -> pkg_arch    aur -> pkg_aur    arch -> pkg_arch + pkg_aur (repo primeiro)
_catalog_legacy_methods() {
    local id m pkg
    for id in "${AIWS_TOOL_IDS[@]}"; do
        m=${AIWS_T[$id.method]:-}
        _in_list "$m" "${AIWS_LEGACY_METHODS[@]}" || continue
        pkg=${AIWS_T[$id.package]:-}
        [[ "$m" != aur ]] && AIWS_T[$id.pkg_arch]=${AIWS_T[$id.pkg_arch]:-$pkg}
        [[ "$m" != pacman ]] && AIWS_T[$id.pkg_aur]=${AIWS_T[$id.pkg_aur]:-$pkg}
        AIWS_T[$id.method]=system
        AIWS_T[$id._legacy_method]=$m
    done
}

# Lê um campo; $3 = valor padrão.
# Dentro do aiws, leia direto: "${AIWS_T[$id.campo]:-padrão}". Cada "$(tget …)"
# abre um subshell (~1 ms); com ~700 entradas isso somava dezenas de segundos.
# tget fica para scripts externos, testes e pipelines.
tget() { local v="${AIWS_T[$1.$2]-}"; printf '%s' "${v:-${3:-}}"; }

_in_list() { local x="$1"; shift; local y; for y in "$@"; do [[ "$x" == "$y" ]] && return 0; done; return 1; }

# Valida todas as entradas. Imprime problemas e retorna 1 se houver algum.
aiws_catalog_validate() {
    local id k bad=0 m dep
    for k in "${!AIWS_T[@]}"; do
        [[ "$k" == *.pkg_* ]] || continue
        case "${k##*.}" in pkg_arch | pkg_aur | pkg_debian | pkg_fedora) ;;
            *) echo "${k%.*}: chave desconhecida ${k##*.} (use pkg_arch, pkg_aur, pkg_debian ou pkg_fedora)"; bad=1 ;;
        esac
    done
    for id in "${AIWS_TOOL_IDS[@]}"; do
        for k in "${AIWS_REQUIRED_KEYS[@]}"; do
            [[ -z "${AIWS_T[$id.$k]:-}" ]] && { echo "$id: campo obrigatório ausente: $k"; bad=1; }
        done
        m=${AIWS_T[$id.method]:-}
        _in_list "$m" "${AIWS_METHODS[@]}" || { echo "$id: método inválido: $m"; bad=1; }
        _in_list "${AIWS_T[$id.kind]:-}" "${AIWS_KINDS[@]}" || { echo "$id: kind inválido: ${AIWS_T[$id.kind]:-}"; bad=1; }
        _in_list "${AIWS_T[$id.priority]:-}" "${AIWS_PRIORITIES[@]}" || { echo "$id: priority inválida"; bad=1; }
        case "$m" in
            system)
                [[ -n "${AIWS_T[$id._legacy_method]:-}" ]] &&
                    log_warn "$id: 'method = ${AIWS_T[$id._legacy_method]}' está obsoleto; use 'method = system' com pkg_arch/pkg_aur (${AIWS_T[$id._file]:-})"
                [[ -n "${AIWS_T[$id.pkg_arch]:-}${AIWS_T[$id.pkg_aur]:-}${AIWS_T[$id.pkg_debian]:-}${AIWS_T[$id.pkg_fedora]:-}" ]] ||
                    { echo "$id: método system exige ao menos um de pkg_arch, pkg_aur, pkg_debian, pkg_fedora"; bad=1; }
                local pk
                for pk in pkg_arch pkg_aur pkg_debian pkg_fedora; do
                    [[ -z "${AIWS_T[$id.$pk]:-}" || "${AIWS_T[$id.$pk]}" =~ ^[a-z0-9][a-z0-9.+_-]*([[:space:]]+[a-z0-9][a-z0-9.+_-]*)*$ ]] ||
                        { echo "$id: $pk inválido: ${AIWS_T[$id.$pk]}"; bad=1; }
                done ;;
            npm|pipx|uv_tool|agy_plugin)
                [[ -z "${AIWS_T[$id.package]:-}" ]] && { echo "$id: método $m exige 'package'"; bad=1; }
                [[ -z "${AIWS_T[$id.ref]:-}" || "${AIWS_T[$id.ref]:-}" =~ ^[0-9a-f]{40}$ ]] ||
                    { echo "$id: 'ref' deve ser um commit SHA-1 completo (40 hex)"; bad=1; }
                # plugin_overlay = <caminho no plugin>=<diretório do repositório aiws> ...
                local ov_p ov_r ov_a
                for ov_p in ${AIWS_T[$id.plugin_overlay]:-}; do
                    [[ -n "${AIWS_T[$id.plugin_path]:-}" ]] || { echo "$id: plugin_overlay exige 'plugin_path'"; bad=1; }
                    ov_r=${ov_p%%=*}; ov_a=${ov_p#*=}
                    if [[ "$ov_p" != *=* || -z "$ov_r" || -z "$ov_a" ]]; then
                        echo "$id: plugin_overlay '$ov_p' deve ter a forma <caminho>=<asset>"; bad=1; continue
                    fi
                    for inc_p in "$ov_r" "$ov_a"; do
                        [[ "$inc_p" == /* || "$inc_p" == . || "$inc_p" == .. || "$inc_p" == ../* || "$inc_p" == */.. || "$inc_p" == */../* ]] &&
                            { echo "$id: plugin_overlay '$inc_p' deve ser relativo e sem '..'"; bad=1; }
                    done
                    [[ -d "$AIWS_ROOT/$ov_a" ]] || { echo "$id: plugin_overlay: asset ausente: $ov_a"; bad=1; }
                done ;;
            claude_plugin|codex_plugin)
                [[ -z "${AIWS_T[$id.package]:-}" || -z "${AIWS_T[$id.marketplace]:-}" ]] &&
                    { echo "$id: método $m exige 'package' e 'marketplace'"; bad=1; } ;;
            claude_mcp|agy_mcp)
                local mcp_cmd mcp_url; mcp_cmd=${AIWS_T[$id.mcp_command]:-}; mcp_url=${AIWS_T[$id.mcp_url]:-}
                if [[ -z "${AIWS_T[$id.mcp_name]:-}" ]] || [[ -z "$mcp_cmd" && -z "$mcp_url" ]] || [[ -n "$mcp_cmd" && -n "$mcp_url" ]]; then
                    echo "$id: método $m exige 'mcp_name' e só um de 'mcp_command' ou 'mcp_url'"; bad=1
                elif [[ -n "$mcp_url" && "$m" != claude_mcp ]]; then
                    echo "$id: 'mcp_url' (MCP remoto HTTP) só é suportado em claude_mcp"; bad=1
                elif [[ -n "$mcp_url" && ! "$mcp_url" =~ ^https://[^[:space:]]+$ ]]; then
                    echo "$id: 'mcp_url' deve ser uma URL https:// sem espaços"; bad=1
                fi ;;
            git_skill)
                [[ -z "${AIWS_T[$id.skill_path]:-}" || -z "${AIWS_T[$id.target]:-}" ]] &&
                    { echo "$id: método git_skill exige 'skill_path' e 'target'"; bad=1; }
                [[ -z "${AIWS_T[$id.ref]:-}" || "${AIWS_T[$id.ref]:-}" =~ ^[0-9a-f]{40}$ ]] ||
                    { echo "$id: 'ref' deve ser um commit SHA-1 completo (40 hex)"; bad=1; }
                [[ "${AIWS_T[$id.skill_path]:-}" == . && -z "${AIWS_T[$id.skill_name]:-}" ]] &&
                    { echo "$id: skill_path = . exige 'skill_name'"; bad=1; }
                local inc_p
                for inc_p in ${AIWS_T[$id.skill_include]:-}; do
                    [[ "$inc_p" == /* || "$inc_p" == .. || "$inc_p" == ../* || "$inc_p" == */.. || "$inc_p" == */../* ]] &&
                        { echo "$id: skill_include '$inc_p' deve ser relativo e sem '..'"; bad=1; }
                done
                for inc_p in ${AIWS_T[$id.skill_strip_keys]:-}; do
                    [[ "$inc_p" =~ ^[A-Za-z0-9_-]+$ && "$inc_p" != name && "$inc_p" != description ]] ||
                        { echo "$id: skill_strip_keys '$inc_p' inválida (name e description são obrigatórias)"; bad=1; }
                done ;;
            git_agent)
                [[ -z "${AIWS_T[$id.agent_path]:-}" || -z "${AIWS_T[$id.target]:-}" ]] &&
                    { echo "$id: método git_agent exige 'agent_path' e 'target'"; bad=1; }
                [[ "${AIWS_T[$id.agent_path]:-}" == *.md && "${AIWS_T[$id.agent_path]:-}" != /* && "${AIWS_T[$id.agent_path]:-}" != *..* ]] ||
                    { echo "$id: agent_path deve ser um .md relativo e sem '..'"; bad=1; }
                [[ -z "${AIWS_T[$id.agent_format]:-}" || "${AIWS_T[$id.agent_format]:-}" =~ ^(md|codex)$ ]] ||
                    { echo "$id: agent_format deve ser md ou codex"; bad=1; }
                [[ -z "${AIWS_T[$id.ref]:-}" || "${AIWS_T[$id.ref]:-}" =~ ^[0-9a-f]{40}$ ]] ||
                    { echo "$id: 'ref' deve ser um commit SHA-1 completo (40 hex)"; bad=1; }
                case "${AIWS_T[$id.agent_local]:-}" in
                    "") ;;
                    yes) [[ -f "$AIWS_ROOT/${AIWS_T[$id.agent_path]:-}" ]] ||
                            { echo "$id: agent_local: arquivo ausente no repositório: ${AIWS_T[$id.agent_path]:-}"; bad=1; } ;;
                    *) echo "$id: agent_local deve ser yes ou vazio"; bad=1 ;;
                esac ;;
            vendor_script)
                [[ "${AIWS_T[$id.source]:-}" == https://* ]] || { echo "$id: vendor_script exige source https://"; bad=1; } ;;
            custom)
                [[ -z "${AIWS_T[$id.installer]:-}" ]] && { echo "$id: método custom exige 'installer'"; bad=1; } ;;
            asset)
                [[ -z "${AIWS_T[$id.asset]:-}" || -z "${AIWS_T[$id.target]:-}" ]] && { echo "$id: método asset exige 'asset' e 'target'"; bad=1; } ;;
        esac
        # URLs sempre HTTPS
        for k in source docs; do
            local u; u=${AIWS_T[$id.$k]:-}
            [[ -n "$u" && "$u" != https://* && "$u" != aur:* && "$u" != repo:* ]] && { echo "$id: $k deve ser https:// ($u)"; bad=1; }
        done
        for k in ${AIWS_T[$id.profiles]:+${AIWS_T[$id.profiles]//,/ }}; do
            [[ "$k" == full ]] && { echo "$id: 'full' é implícito; remova-o de 'profiles'"; bad=1; continue; }
            _in_list "$k" "${AIWS_PROFILES[@]}" || { echo "$id: perfil desconhecido: $k (perfis: ${AIWS_PROFILES[*]})"; bad=1; }
        done
        for dep in ${AIWS_T[$id.depends]:+${AIWS_T[$id.depends]//,/ }}; do
            [[ -n "${AIWS_T[$dep.name]+x}" ]] || { echo "$id: depends referencia ferramenta inexistente: $dep"; bad=1; }
        done
    done
    return $bad
}

# Seleciona ids conforme filtros. Usa variáveis globais:
#   AIWS_SEL_ALL AIWS_SEL_CATEGORY AIWS_SEL_ONLY AIWS_SEL_EXCLUDE AIWS_SEL_PROFILE + argumentos posicionais
aiws_catalog_select() {
    local id cat prof p hit profiles=""
    local -a wanted=("$@") out=()
    local only=",${AIWS_SEL_ONLY:-}," excl=",${AIWS_SEL_EXCLUDE:-},"
    [[ -n "${AIWS_SEL_PROFILE:-}" ]] && profiles=$(aiws_profiles_resolve "$AIWS_SEL_PROFILE")
    for id in "${wanted[@]}"; do
        [[ -n "${AIWS_T[$id.name]+x}" ]] || die "Ferramenta desconhecida: $id (veja 'aiws list')"
    done
    for id in "${AIWS_TOOL_IDS[@]}"; do
        cat=${AIWS_T[$id.category]:-}; prof=",${AIWS_T[$id.profiles]:-},"
        if ((${#wanted[@]})); then
            _in_list "$id" "${wanted[@]}" || continue
        elif [[ -n "${AIWS_SEL_ONLY:-}" ]]; then
            [[ "$only" == *",$id,"* ]] || continue
        elif [[ -n "${AIWS_SEL_CATEGORY:-}" ]]; then
            [[ ",${AIWS_SEL_CATEGORY}," == *",$cat,"* ]] || continue
        elif [[ -n "$profiles" ]]; then
            # 'full' = todas as elegíveis; demais perfis vêm da chave 'profiles'
            hit=0
            for p in ${profiles//,/ }; do
                if [[ "$p" == full ]]; then aiws_tool_eligible "$id" && hit=1
                elif [[ "$prof" == *",$p,"* ]]; then hit=1; fi
            done
            ((hit)) || continue
        elif [[ "${AIWS_SEL_ALL:-0}" == 1 ]]; then
            # --all = todas as elegíveis: nunca inclui 'manual' nem itens deprecated
            aiws_tool_eligible "$id" || continue
        else
            continue
        fi
        [[ "$excl" == *",$id,"* ]] && continue
        out+=("$id")
    done
    printf '%s\n' "${out[@]}"
}
