#!/usr/bin/env bash
# shellcheck shell=bash
# ==============================================================================
# aiws - adaptadores de instalação (pacman, AUR, npm, pipx, uv, scripts de
# fornecedor, plugins do Claude Code, assets do repositório e instaladores custom)
#
# Contrato de cada adaptador:
#   _<method>_installed <id>   -> 0 se instalado; define AIWS_DET_VER
#   _<method>_install   <id>   -> instala (respeita --dry-run / confirmação)
#   _<method>_update    <id>   -> atualiza ou explica por que não
#   _<method>_available <id>   -> imprime versão disponível (se verificável)
# ==============================================================================

[[ -n "${_AIWS_ADAPTERS_LOADED:-}" ]] && return 0
_AIWS_ADAPTERS_LOADED=1

# shellcheck source=skillscan.sh
source "$AIWS_ROOT/lib/skillscan.sh"

AIWS_DET_VER=""
AIWS_DET_HOW=""

_expand_home() { local p="$1"; printf '%s' "${p/#\~/$(aiws_real_home)}"; }

_record_install() {
    local id="$1" ver="$2"
    [[ "$AIWS_DRY_RUN" == 1 ]] && return 0
    mkdir -p "$(aiws_state_dir)"
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -Is)" "$id" "${AIWS_T[$id.method]:-}" \
        "${AIWS_T[$id.package]:-}" "${ver:-?}" "${AIWS_T[$id.source]:-}" >>"$(aiws_state_dir)/installs.tsv"
}

# ------------------------------------------------------------------ pacman / AUR
_pacman_installed() {
    local v
    v=$(pacman -Q "${AIWS_T[$1.package]:-}" 2>/dev/null) || return 1
    AIWS_DET_VER="${v##* }"
}
_aur_installed() { _pacman_installed "$1"; }
_arch_installed() { _pacman_installed "$1"; }

_pacman_in_repos() { pacman -Si "$1" >/dev/null 2>&1; }

_pacman_available() { pacman -Si "${AIWS_T[$1.package]:-}" 2>/dev/null | awk -F': *' '/^Version/{print $2; exit}'; }
_aur_available() {
    aiws_fetch "https://aur.archlinux.org/rpc/v5/info?arg%5B%5D=${AIWS_T[$1.package]:-}" 2>/dev/null |
        python3 -c 'import json,sys; r=json.load(sys.stdin)["results"]; print(r[0]["Version"] if r else "")' 2>/dev/null
}
_arch_available() {
    if _pacman_in_repos "${AIWS_T[$1.package]:-}"; then _pacman_available "$1"; else _aur_available "$1"; fi
}

_pacman_install() {
    local id="$1" pkg; pkg=${AIWS_T[$id.package]:-}
    _pacman_in_repos "$pkg" || { log_error "$pkg não está nos repositórios sincronizados"; return 1; }
    # Pendências de atualização = risco de atualização parcial. Nunca rodamos -Sy.
    if aiws_has checkupdates && [[ -n "$(checkupdates 2>/dev/null | head -n1)" ]]; then
        log_warn "Há atualizações pendentes no sistema. Instalar pacotes novos sobre uma base desatualizada"
        log_warn "pode causar atualização parcial. Recomendado: 'sudo pacman -Syu' antes."
        aiws_confirm "Instalar $pkg mesmo assim (pacman -S --needed, sem -y)?" review || return 2
    fi
    log_info "Pacote oficial: $pkg (repo: $(pacman -Si "$pkg" | awk -F': *' '/^Repository/{print $2; exit}'))"
    aiws_confirm "Executar: sudo pacman -S --needed $pkg ?" safe || return 2
    local -a extra=()
    [[ "$AIWS_YES" == 1 ]] && extra=(--noconfirm)
    aiws_run sudo pacman -S --needed "${extra[@]}" "$pkg"
}

_aur_helper() { if aiws_has paru; then echo paru; elif aiws_has yay; then echo yay; fi; }

_aur_install() {
    local id="$1" pkg helper info url
    pkg=${AIWS_T[$id.package]:-}
    helper=$(_aur_helper)
    url="https://aur.archlinux.org/packages/$pkg"
    info=$(aiws_fetch "https://aur.archlinux.org/rpc/v5/info?arg%5B%5D=$pkg" 2>/dev/null |
        python3 -c 'import json,sys,datetime
r=json.load(sys.stdin)["results"]
if not r: sys.exit(1)
r=r[0]; t=lambda x: datetime.datetime.fromtimestamp(x).date() if x else "-"
print("versão={} mantenedor={} votos={} atualizado={} desatualizado={} upstream={}".format(
    r["Version"], r.get("Maintainer") or "ÓRFÃO", r["NumVotes"], t(r["LastModified"]), t(r.get("OutOfDate")), r.get("URL")))' 2>/dev/null) ||
        { log_error "Pacote AUR '$pkg' não encontrado"; return 1; }
    log_warn "AUR é mantido pela comunidade e é potencialmente não confiável: $url"
    log_info "$info"
    if [[ -z "$helper" ]]; then
        log_warn "Nenhum AUR helper (paru/yay). Instalação manual sem privilégios:"
        log_warn "  git clone https://aur.archlinux.org/$pkg.git && cd $pkg && less PKGBUILD && makepkg -si"
        return 2
    fi
    if [[ "$AIWS_DRY_RUN" != 1 && "$AIWS_NON_INTERACTIVE" != 1 && -t 0 ]]; then
        local tmp; tmp=$(mktemp)
        if aiws_download "https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD?h=$pkg" "$tmp"; then
            log_info "Revise o PKGBUILD (fontes, checksums, comandos). Feche o pager para continuar."
            "${PAGER:-less}" "$tmp" || true
        fi
        rm -f "$tmp"
    fi
    # AUR nunca é aceito por --yes: exige revisão humana
    aiws_confirm "Revisou o PKGBUILD e deseja construir/instalar '$pkg' via $helper (sem --noconfirm)?" review || return 2
    aiws_run "$helper" -S --needed "$pkg"
}

_arch_install() {
    if _pacman_in_repos "${AIWS_T[$1.package]:-}"; then _pacman_install "$1"; else _aur_install "$1"; fi
}

_pacman_update() {
    log_info "${AIWS_T[$1.package]:-}: pacote do sistema — atualize junto com o sistema inteiro ('sudo pacman -Syu' ou '$(_aur_helper || echo yay) -Syu'). O aiws não faz atualização parcial."
    return 4
}
_aur_update() { _pacman_update "$1"; }
_arch_update() { _pacman_update "$1"; }

# ------------------------------------------------------------------ npm
_npm_prefix_ok() {
    local prefix; prefix=$(npm prefix -g 2>/dev/null) || return 1
    if [[ ! -w "$prefix" && ! -w "$prefix/lib/node_modules" ]]; then
        log_error "Prefixo global do npm não é gravável pelo usuário: $prefix"
        log_error "O aiws nunca usa 'sudo npm install -g'. Use o Node do NVM (ou ajuste 'npm config set prefix ~/.local')."
        return 1
    fi
    log_debug "npm global prefix: $prefix (gerenciador: $(aiws_node_manager))"
}

_npm_installed() {
    local pkg out; pkg=${AIWS_T[$1.package]:-}
    out=$(npm ls -g --depth=0 --json "$pkg" 2>/dev/null) || return 1
    AIWS_DET_VER=$(python3 -c 'import json,sys; d=json.load(sys.stdin).get("dependencies",{}); print(next(iter(d.values()),{}).get("version",""))' <<<"$out" 2>/dev/null)
    [[ -n "$AIWS_DET_VER" ]]
}
_npm_available() { npm view "${AIWS_T[$1.package]:-}" version 2>/dev/null; }

_npm_reshim() { [[ "$(aiws_node_manager)" == asdf ]] && aiws_run asdf reshim nodejs; return 0; }

_npm_install() {
    local pkg; pkg=${AIWS_T[$1.package]:-}
    _npm_prefix_ok || return 1
    log_info "npm: $pkg (registro: https://www.npmjs.com/package/$pkg)"
    aiws_confirm "Executar: npm install -g $pkg ?" safe || return 2
    aiws_run npm install -g --no-fund --no-audit "$pkg" && _npm_reshim
}
_npm_update() {
    local pkg cur new; pkg=${AIWS_T[$1.package]:-}
    _npm_prefix_ok || return 1
    _npm_installed "$1" && cur=$AIWS_DET_VER
    new=$(_npm_available "$1")
    if [[ -n "$cur" && "$cur" == "$new" ]]; then log_ok "$pkg já está na última versão ($cur)"; return 0; fi
    aiws_confirm "Atualizar $pkg ${cur:-?} -> ${new:-latest}?" safe || return 2
    aiws_run npm install -g --no-fund --no-audit "$pkg@latest" && _npm_reshim
}

# ------------------------------------------------------------------ pipx / uv
_pypi_latest() {
    aiws_fetch "https://pypi.org/pypi/$1/json" 2>/dev/null |
        python3 -c 'import json,sys; print(json.load(sys.stdin)["info"]["version"])' 2>/dev/null
}

_pipx_installed() {
    local pkg; pkg=${AIWS_T[$1.package]:-}
    aiws_has pipx || return 1
    AIWS_DET_VER=$(pipx list --json 2>/dev/null | python3 -c '
import json,sys
v=json.load(sys.stdin).get("venvs",{}).get(sys.argv[1])
print(v["metadata"]["main_package"]["package_version"] if v else "")' "$pkg" 2>/dev/null)
    [[ -n "$AIWS_DET_VER" ]]
}
_pipx_available() { _pypi_latest "${AIWS_T[$1.package]:-}"; }
_pipx_install() {
    local pkg; pkg=${AIWS_T[$1.package]:-}
    aiws_has pipx || { log_error "pipx ausente (pré-requisito). Instale com: sudo pacman -S python-pipx"; return 1; }
    log_info "PyPI: https://pypi.org/project/$pkg/ (ambiente isolado via pipx)"
    aiws_confirm "Executar: pipx install $pkg ?" safe || return 2
    aiws_run pipx install "$pkg"
}
_pipx_update() {
    aiws_confirm "Executar: pipx upgrade ${AIWS_T[$1.package]:-} ?" safe || return 2
    aiws_run pipx upgrade "${AIWS_T[$1.package]:-}"
}

_uv_tool_installed() {
    local pkg line; pkg=${AIWS_T[$1.package]:-}
    aiws_has uv || return 1
    line=$(uv tool list 2>/dev/null | grep -E "^${pkg} v" | head -n1) || return 1
    AIWS_DET_VER="${line##* v}"
}
_uv_tool_available() { _pypi_latest "${AIWS_T[$1.package]:-}"; }
_uv_tool_install() {
    local pkg; pkg=${AIWS_T[$1.package]:-}
    aiws_has uv || { log_error "uv ausente. Instale com: sudo pacman -S uv"; return 1; }
    log_info "PyPI: https://pypi.org/project/$pkg/ (ambiente isolado via 'uv tool')"
    aiws_confirm "Executar: uv tool install $pkg ?" safe || return 2
    aiws_run uv tool install "$pkg"
}
_uv_tool_update() {
    aiws_confirm "Executar: uv tool upgrade ${AIWS_T[$1.package]:-} ?" safe || return 2
    aiws_run uv tool upgrade "${AIWS_T[$1.package]:-}"
}

# ------------------------------------------------------------------ scripts oficiais de fornecedores
_vendor_script_installed() { return 1; }   # detecção feita pelo campo 'bin' (genérico)
_vendor_script_available() { return 0; }

_vendor_script_install() {
    local id="$1" url cache f sum
    url=${AIWS_T[$id.source]:-}
    cache="$(aiws_cache_dir)/scripts"
    f="$cache/$id-$(date +%Y%m%d%H%M%S).sh"
    log_info "Instalador oficial do fornecedor: $url"
    if [[ "$AIWS_DRY_RUN" == 1 ]]; then
        printf '%s[dry-run]%s baixar %s -> %s e executar com bash %s\n' "$C_BLUE" "$C_NC" "$url" "$f" "${AIWS_T[$id.script_args]:-}"
        return 0
    fi
    mkdir -p "$cache"
    aiws_download "$url" "$f" || { log_error "Falha no download de $url"; return 1; }
    sum=$(aiws_sha256 "$f")
    log_info "Script salvo em $f (sha256 $sum, $(wc -l <"$f") linhas) para auditoria."
    if [[ "$AIWS_NON_INTERACTIVE" != 1 && "$AIWS_YES" != 1 && -t 0 ]] && aiws_confirm "Ver o script antes de executar?" review; then
        "${PAGER:-less}" "$f" || true
    fi
    aiws_confirm "Executar o instalador oficial de ${AIWS_T[$id.name]:-} (sem sudo)?" safe || return 2
    local -a args=()
    read -r -a args <<<"${AIWS_T[$id.script_args]:-}"
    _aiws_log_to_file RUN "bash $f ${args[*]}"
    bash "$f" "${args[@]}"
}
_vendor_script_update() {
    local cmd; cmd=${AIWS_T[$1.update]:-}
    if [[ -n "$cmd" && "$cmd" != reinstall ]]; then
        local -a argv; read -r -a argv <<<"$cmd"
        aiws_confirm "Executar: $cmd ?" safe || return 2
        aiws_run "${argv[@]}"
    else
        _vendor_script_install "$1"
    fi
}

# ------------------------------------------------------------------ plugins do Claude Code
_claude_plugin_installed() {
    local pkg; pkg=${AIWS_T[$1.package]:-}
    aiws_has claude || return 1
    claude plugin list 2>/dev/null | grep -qF "$pkg" || return 1
    AIWS_DET_VER=$(claude plugin list 2>/dev/null | grep -A2 -F "$pkg" | grep -oE 'Version: [^ ]+' | head -n1 | cut -d' ' -f2)
}
_claude_plugin_available() { return 0; }
_claude_plugin_install() {
    local id="$1" pkg mp
    pkg=${AIWS_T[$id.package]:-}; mp=${AIWS_T[$id.marketplace]:-}
    aiws_has claude || { log_error "Claude Code não encontrado"; return 1; }
    claude plugin --help 2>/dev/null | grep -q 'marketplace' || { log_error "Esta versão do Claude Code não suporta 'claude plugin marketplace'"; return 1; }
    log_info "Plugin $pkg do marketplace $mp (https://github.com/$mp)"
    log_warn "Plugins alteram a configuração do Claude Code (~/.claude). Um backup de settings.json será criado."
    # Se o catálogo marca modifies_config, a confirmação já foi feita em aiws_tool_install
    if [[ "${AIWS_T[$id.modifies_config]:-}" != yes ]]; then
        aiws_confirm "Adicionar marketplace '$mp' e instalar '$pkg'?" review || return 2
    fi
    aiws_backup_path "$(aiws_real_home)/.claude/settings.json"
    if ! claude plugin marketplace list 2>/dev/null | grep -qF "${pkg#*@}"; then
        aiws_run claude plugin marketplace add "$mp" || return 1
    fi
    aiws_run claude plugin install "$pkg"
}
_claude_plugin_update() {
    if claude plugin --help 2>/dev/null | grep -qE '^\s+update'; then
        aiws_confirm "Executar: claude plugin update ${AIWS_T[$1.package]:-} ?" safe || return 2
        aiws_run claude plugin update "${AIWS_T[$1.package]:-}"
    else
        log_info "Atualize pelo Claude Code: /plugin (marketplace ${AIWS_T[$1.marketplace]:-})"
    fi
}

# ------------------------------------------------------------------ plugins do Codex
_codex_plugin_installed() {
    local pkg mp_name p_name cache_dir out
    pkg=${AIWS_T[$1.package]:-}; p_name="${pkg%@*}"; mp_name="${pkg#*@}"
    aiws_has codex || return 1
    cache_dir="$(aiws_real_home)/.codex/plugins/cache/$mp_name/$p_name"
    if [[ -d "$cache_dir" ]]; then
        AIWS_DET_VER=$(find "$cache_dir" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | sort -V | tail -n1)
        [[ -n "$AIWS_DET_VER" ]] && return 0
    fi
    out=$(codex plugin list -m "$mp_name" --json 2>/dev/null) || return 1
    AIWS_DET_VER=$(python3 -c '
import json, sys
for p in json.load(sys.stdin).get("installed", []):
    if p.get("pluginId") == sys.argv[1] or p.get("name") == sys.argv[1].split("@")[0]:
        print(p.get("version") or "installed")
        sys.exit(0)
sys.exit(1)
' "$pkg" <<<"$out" 2>/dev/null) || return 1
    [[ -n "$AIWS_DET_VER" ]]
}
_codex_plugin_available() { return 0; }
_codex_plugin_install() {
    local id="$1" pkg mp
    pkg=${AIWS_T[$id.package]:-}; mp=${AIWS_T[$id.marketplace]:-}
    aiws_has codex || { log_error "Codex CLI não encontrado"; return 1; }
    codex plugin --help 2>/dev/null | grep -q 'marketplace' || { log_error "Esta versão do Codex não suporta 'codex plugin marketplace'"; return 1; }
    log_info "Plugin $pkg do marketplace $mp (https://github.com/$mp)"
    log_warn "Plugins alteram a configuração do Codex (~/.codex). Um backup de config.toml será criado."
    if [[ "${AIWS_T[$id.modifies_config]:-}" != yes ]]; then
        aiws_confirm "Adicionar marketplace '$mp' e instalar '$pkg'?" review || return 2
    fi
    aiws_backup_path "$(aiws_real_home)/.codex/config.toml"
    if ! codex plugin marketplace list 2>/dev/null | awk 'NR>1 {print $1}' | grep -qxF "${pkg#*@}"; then
        aiws_run codex plugin marketplace add "$mp" || return 1
    fi
    aiws_run codex plugin add "$pkg"
}
_codex_plugin_update() {
    local pkg; pkg=${AIWS_T[$1.package]:-}
    aiws_confirm "Executar: codex plugin marketplace upgrade ${pkg#*@} && codex plugin add $pkg ?" safe || return 2
    aiws_run codex plugin marketplace upgrade "${pkg#*@}" && aiws_run codex plugin add "$pkg"
}

# ------------------------------------------------------------------ plugins do Antigravity CLI (agy)
_agy_plugin_installed() {
    local pkg pjson out
    pkg=${AIWS_T[$1.package]:-}; pkg="${pkg%%@*}"
    aiws_has agy || return 1
    pjson="$(aiws_real_home)/.gemini/config/plugins/$pkg/plugin.json"
    if [[ -f "$pjson" ]]; then
        AIWS_DET_VER=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("version",""))' "$pjson" 2>/dev/null || true)
        [[ -n "$AIWS_DET_VER" ]] || AIWS_DET_VER="installed"
        return 0
    fi
    out=$(agy plugin list 2>/dev/null) || return 1
    grep -qE "\"name\"[[:space:]]*:[[:space:]]*\"$pkg\"|^[[:space:]]*-[[:space:]]+$pkg([[:space:]]|$)" <<<"$out" || return 1
    AIWS_DET_VER="installed"
}
_agy_plugin_available() { return 0; }
# Alvo de 'agy plugin install': plugin@marketplace, a URL do repositório ou, com
# 'plugin_path', o subdiretório de um clone raso/esparso do repositório.
# 'plugin_overlay' (<caminho no plugin>=<diretório do repositório aiws> ...) troca
# diretórios do plugin por versões locais numa cópia de preparo; o clone fica intacto.
_agy_plugin_target() {
    local id="$1" pkg src sub dir
    pkg=${AIWS_T[$id.package]:-}; src=${AIWS_T[$id.source]:-}; sub=${AIWS_T[$id.plugin_path]:-}
    if [[ "$pkg" == *@* ]]; then printf '%s' "$pkg"; return 0; fi
    if [[ -n "$sub" ]]; then
        dir="$(aiws_cache_dir)/src/$id"
        # plugin_path = . : o plugin é a raiz do repositório (clone completo); 'ref' fixa o commit
        if [[ "$sub" == . ]]; then
            _git_shallow_fetch "$src" "$dir" "" "${AIWS_T[$id.ref]:-}" >&2 || return 1
        else
            _git_shallow_fetch "$src" "$dir" "$sub" "${AIWS_T[$id.ref]:-}" >&2 || return 1
            dir="$dir/$sub"
        fi
        [[ -n "${AIWS_T[$id.plugin_overlay]:-}" ]] && { _agy_plugin_stage "$id" "$dir" || return 1; return 0; }
        printf '%s' "$dir"; return 0
    fi
    printf '%s' "$src"
}
_agy_plugin_stage() {
    local id="$1" from="$2" stage pair rel asset
    stage="$(aiws_cache_dir)/stage/$id"
    {
        aiws_run rm -rf "$stage" && aiws_run mkdir -p "$stage" && aiws_run cp -a "$from/." "$stage/" &&
            aiws_run rm -rf "$stage/.git"
    } >&2 || return 1
    for pair in ${AIWS_T[$id.plugin_overlay]:-}; do
        rel=${pair%%=*}; asset=${pair#*=}
        [[ -d "$AIWS_ROOT/$asset" ]] || { log_error "plugin_overlay: asset ausente: $asset"; return 1; }
        {
            aiws_run rm -rf "$stage/$rel" && aiws_run mkdir -p "$stage/$rel" &&
                aiws_run cp -a "$AIWS_ROOT/$asset/." "$stage/$rel/"
        } >&2 || return 1
    done
    printf '%s' "$stage"
}
_agy_plugin_install() {
    local id="$1" pkg target
    pkg=${AIWS_T[$id.package]:-}
    aiws_has agy || { log_error "Antigravity CLI (agy) não encontrado"; return 1; }
    target=$(_agy_plugin_target "$id") || { log_error "Falha ao obter ${AIWS_T[$id.source]:-}"; return 1; }
    grep -qw 'install' <<<"$(agy plugin help 2>&1)" || { log_error "Esta versão do agy não suporta 'agy plugin install'"; return 1; }
    log_info "Plugin $pkg ($target)"
    log_warn "Plugins alteram ~/.gemini/config/plugins/$pkg. Um backup de config.json e import_manifest.json será criado."
    if [[ "${AIWS_T[$id.modifies_config]:-}" != yes ]]; then
        aiws_confirm "Instalar plugin '$pkg' no Antigravity CLI?" review || return 2
    fi
    aiws_backup_path "$(aiws_real_home)/.gemini/config/config.json"
    aiws_backup_path "$(aiws_real_home)/.gemini/config/import_manifest.json"
    aiws_run agy plugin install "$target"
}
_agy_plugin_update() {
    local id="$1" pkg target
    pkg=${AIWS_T[$id.package]:-}
    target=$(_agy_plugin_target "$id") || { log_error "Falha ao obter ${AIWS_T[$id.source]:-}"; return 1; }
    aiws_confirm "Atualizar plugin $pkg via 'agy plugin install $target'?" safe || return 2
    aiws_run agy plugin install "$target"
}

# ------------------------------------------------------------------ git: clone raso (opcionalmente esparso)
# _git_shallow_fetch <url> <dir> [subpath]: clona/atualiza só o HEAD; com subpath,
# baixa apenas os blobs desse diretório (sparse-checkout).
# ref opcional: commit a fixar (ex.: o commit auditado); vazio = HEAD do remoto
_git_shallow_fetch() {
    local url="$1" dir="$2" sub="${3:-}" ref="${4:-}"
    aiws_has git || { log_error "git não encontrado no PATH"; return 1; }
    if [[ -d "$dir/.git" ]]; then
        # Commit fixado já presente: dispensa a rede
        if [[ -z "$ref" || "$(git -C "$dir" rev-parse HEAD 2>/dev/null)" != "$ref" ]]; then
            aiws_run git -C "$dir" fetch --depth 1 origin "${ref:-HEAD}" || return 1
            aiws_run git -C "$dir" reset --hard FETCH_HEAD || return 1
        fi
    else
        aiws_run mkdir -p "$(dirname "$dir")" || return 1
        if [[ -n "$sub" ]]; then
            aiws_run git clone --depth 1 --filter=blob:none --sparse "$url" "$dir" || return 1
        else
            aiws_run git clone --depth 1 "$url" "$dir" || return 1
        fi
        if [[ -n "$ref" ]]; then
            aiws_run git -C "$dir" fetch --depth 1 origin "$ref" || return 1
            aiws_run git -C "$dir" reset --hard FETCH_HEAD || return 1
        fi
    fi
    [[ -n "$sub" ]] && { aiws_run git -C "$dir" sparse-checkout set "$sub" || return 1; }
    return 0
}

# ------------------------------------------------------------------ servidores MCP (Claude Code / agy)
# Campos: mcp_name e mcp_command (argv sem shell) ou, só no Claude Code,
# mcp_url (servidor remoto HTTP, https://). Detecção lê o JSON de config
# diretamente (sem health check de rede).
_mcp_json_has() {
    python3 -c 'import json,sys
try: d=json.load(open(sys.argv[1]))
except Exception: sys.exit(1)
sys.exit(0 if sys.argv[2] in (d.get("mcpServers") or {}) else 1)' "$1" "$2" 2>/dev/null
}
_mcp_argv() { local -a a; read -r -a a <<<"${AIWS_T[$1.mcp_command]:-}"; printf '%s\n' "${a[@]}"; }

_claude_mcp_installed() {
    aiws_has claude || return 1
    _mcp_json_has "$(aiws_real_home)/.claude.json" "${AIWS_T[$1.mcp_name]:-}" || return 1
    AIWS_DET_VER="user"
}
_claude_mcp_available() { return 0; }
_claude_mcp_install() {
    local id="$1" name url; name=${AIWS_T[$id.mcp_name]:-}; url=${AIWS_T[$id.mcp_url]:-}
    local -a argv; mapfile -t argv < <(_mcp_argv "$id")
    aiws_has claude || { log_error "Claude Code não encontrado"; return 1; }
    if _claude_mcp_installed "$id"; then log_ok "MCP '$name' já está no Claude Code (escopo user)"; return 0; fi
    log_info "MCP '$name' (escopo user): ${url:-${argv[*]}}"
    if [[ "${AIWS_T[$id.modifies_config]:-}" != yes ]]; then
        aiws_confirm "Adicionar o MCP '$name' ao Claude Code?" review || return 2
    fi
    aiws_backup_path "$(aiws_real_home)/.claude.json"
    # mcp_url: servidor remoto (transporte HTTP); senão, processo stdio local.
    if [[ -n "$url" ]]; then
        aiws_run claude mcp add --scope user --transport http "$name" "$url"
    else
        aiws_run claude mcp add --scope user "$name" -- "${argv[@]}"
    fi
}
_claude_mcp_update() {
    if [[ -n "${AIWS_T[$1.mcp_url]:-}" ]]; then
        log_info "O MCP '${AIWS_T[$1.mcp_name]:-}' é remoto (${AIWS_T[$1.mcp_url]:-}): não há nada a atualizar localmente."
    elif [[ "${AIWS_T[$1.mcp_command]:-}" == npx* ]]; then
        log_info "O MCP '${AIWS_T[$1.mcp_name]:-}' usa @latest: o npx resolve a versão nova a cada início."
    else
        log_info "O MCP '${AIWS_T[$1.mcp_name]:-}' roda o binário do PATH: atualize o pacote dele (ex.: aiws update gopls)."
    fi
}

_agy_mcp_installed() {
    aiws_has agy || return 1
    _mcp_json_has "$(aiws_real_home)/.gemini/config/mcp_config.json" "${AIWS_T[$1.mcp_name]:-}" || return 1
    AIWS_DET_VER="configurado"
}
_agy_mcp_available() { return 0; }
_agy_mcp_install() {
    local id="$1" name; name=${AIWS_T[$id.mcp_name]:-}
    local -a argv; mapfile -t argv < <(_mcp_argv "$id")
    aiws_has agy || { log_error "Antigravity CLI (agy) não encontrado"; return 1; }
    grep -qw 'add' <<<"$(agy mcp help 2>&1)" || { log_error "Esta versão do agy não suporta 'agy mcp add'"; return 1; }
    if _agy_mcp_installed "$id"; then log_ok "MCP '$name' já está no Antigravity CLI"; return 0; fi
    log_info "MCP '$name': ${argv[*]}"
    if [[ "${AIWS_T[$id.modifies_config]:-}" != yes ]]; then
        aiws_confirm "Adicionar o MCP '$name' ao Antigravity CLI?" review || return 2
    fi
    aiws_backup_path "$(aiws_real_home)/.gemini/config/mcp_config.json"
    aiws_run agy mcp add "$name" -- "${argv[@]}"
}
_agy_mcp_update() { _claude_mcp_update "$1"; }

# ------------------------------------------------------------------ skill avulsa de um repositório git
# Campos: source (repo https), skill_path (diretório com SKILL.md no repo),
# target (diretório de skills do agente, ex.: ~/.claude/skills). Opcionais:
# skill_name (nome do diretório de destino; padrão = basename de skill_path) e
# ref (commit fixado, ex.: o auditado; padrão = HEAD). O commit instalado fica
# em <state>/skills/<id>.commit.
# skill_path = . indica que a skill é a raiz do repositório: o clone é completo e
# skill_include (caminhos relativos separados por espaço, ex.: "SKILL.md scripts")
# limita o que é copiado, para não levar .git, site, workshop e imagens do repo.
_git_skill_name() { local n; n=${AIWS_T[$1.skill_name]:-}; printf '%s' "${n:-$(basename "${AIWS_T[$1.skill_path]:-}")}"; }
_git_skill_dst() { printf '%s/%s' "$(_expand_home "${AIWS_T[$1.target]:-}")" "$(_git_skill_name "$1")"; }
# Caminhos copiados, relativos a skill_path ("." = o diretório inteiro)
_git_skill_parts() { local inc; inc=${AIWS_T[$1.skill_include]:-}; printf '%s\n' ${inc:-.}; }
# 0 se cada caminho copiado já é igual no destino
_git_skill_same() {
    local srcdir="$1" dst="$2" p
    while IFS= read -r p; do
        diff -rq "$srcdir/$p" "$dst/$p" >/dev/null 2>&1 || return 1
    done < <(_git_skill_parts "$3")
}
_git_skill_copy() {
    local srcdir="$1" dst="$2" p
    while IFS= read -r p; do
        if [[ "$p" == . ]]; then
            aiws_run cp -a "$srcdir/." "$dst/" || return 1
        else
            [[ -e "$srcdir/$p" ]] || { log_error "skill_include: $p ausente no repositório"; return 1; }
            aiws_run mkdir -p "$dst/$(dirname "$p")" || return 1
            aiws_run cp -a "$srcdir/$p" "$dst/$p" || return 1
        fi
    done < <(_git_skill_parts "$3")
}
# skill_strip_keys (chaves do frontmatter do SKILL.md, separadas por espaço) são
# removidas da cópia instalada. Uso: allowed-tools, que pré-aprova ferramentas
# (ex.: Bash(git:*), que inclui git push) enquanto a skill está ativa.
_skill_strip_frontmatter() {
    python3 -I -c '
import re, sys
path, keys = sys.argv[1], set(sys.argv[2:])
text = open(path, encoding="utf-8").read()
m = re.match(r"(---\n)(.*?\n)(---\n.*)\Z", text, re.S)
if not m:
    sys.exit("frontmatter ausente em " + path)
out, skip = [], False
for line in m.group(2).splitlines(keepends=True):
    top = re.match(r"([A-Za-z0-9_-]+):", line)
    if top:
        skip = top.group(1) in keys
    if not skip:
        out.append(line)
open(path, "w", encoding="utf-8").write(m.group(1) + "".join(out) + m.group(3))
' "$@"
}
# Diretório a comparar/copiar: o próprio srcdir, ou uma cópia temporária com o
# frontmatter filtrado quando a entrada define skill_strip_keys.
_git_skill_stage() {
    local keys tmp; keys=${AIWS_T[$1.skill_strip_keys]:-}
    [[ -z "$keys" ]] && { printf '%s' "$2"; return 0; }
    tmp=$(mktemp -d) || return 1
    # shellcheck disable=SC2086 # keys é uma lista separada por espaço
    if ! { cp -a "$2/." "$tmp/" && rm -rf "$tmp/.git" && _skill_strip_frontmatter "$tmp/SKILL.md" $keys; }; then
        rm -rf "$tmp"; return 1
    fi
    printf '%s' "$tmp"
}
_git_skill_installed() {
    local dst state
    dst=$(_git_skill_dst "$1"); state="$(aiws_state_dir)/skills/$1.commit"
    [[ -f "$dst/SKILL.md" ]] || return 1
    AIWS_DET_VER=$(cat "$state" 2>/dev/null || echo externo)
}
_git_skill_available() {
    local ref; ref=${AIWS_T[$1.ref]:-}
    [[ -n "$ref" ]] && { printf '%s\n' "${ref:0:7}"; return 0; }
    aiws_has git && git ls-remote "${AIWS_T[$1.source]:-}" HEAD 2>/dev/null | cut -c1-7
}
_git_skill_install() {
    local id="$1" src sub dir dst state
    src=${AIWS_T[$id.source]:-}; sub=${AIWS_T[$id.skill_path]:-}
    # Um clone por repositório, compartilhado pelas skills dele (instalações são sequenciais: flock)
    dir="$(aiws_cache_dir)/src/git-skill/$(printf '%s' "${src#*://}" | tr -c 'A-Za-z0-9._-' '_')"
    dst=$(_git_skill_dst "$id"); state="$(aiws_state_dir)/skills/$id.commit"
    # Skill na raiz: clone completo, sem sparse-checkout
    if [[ "$sub" == . ]]; then
        _git_shallow_fetch "$src" "$dir" "" "${AIWS_T[$id.ref]:-}" || { log_error "Falha ao obter $src"; return 1; }
    else
        _git_shallow_fetch "$src" "$dir" "$sub" "${AIWS_T[$id.ref]:-}" || { log_error "Falha ao obter $src"; return 1; }
    fi
    if [[ "$AIWS_DRY_RUN" == 1 && ! -d "$dir/$sub" ]]; then
        printf '%s[dry-run]%s copiar %s/%s para %s\n' "$C_BLUE" "$C_NC" "$src" "$sub" "$dst"
        return 0
    fi
    [[ -f "$dir/$sub/SKILL.md" ]] || { log_error "SKILL.md ausente em $src/$sub"; return 1; }
    local stage rc=0
    stage=$(_git_skill_stage "$id" "$dir/$sub") || { log_error "Falha ao filtrar o frontmatter de $src/$sub"; return 1; }
    local same=0
    [[ -e "$dst" ]] && _git_skill_same "$stage" "$dst" "$id" && same=1
    # Triagem antes de qualquer cópia: o que chega ao agente é exatamente o stage varrido
    [[ $same == 1 ]] || aiws_skill_scan "$stage" "$(_git_skill_name "$id")" || rc=$?
    if [[ $rc == 0 && -e "$dst" ]]; then
        if [[ $same == 1 ]]; then log_ok "$dst já está atualizado"
        else
            # Só substitui sem perguntar o que o próprio aiws instalou
            if [[ ! -f "$state" ]]; then
                log_warn "$dst existe e não foi instalado pelo aiws."
                aiws_confirm "Substituir $dst (um backup será criado antes)?" review || rc=2
            fi
            if [[ $rc == 0 ]]; then
                aiws_backup_path "$dst"
                aiws_run rm -rf "$dst" || rc=1
            fi
        fi
    fi
    if [[ $rc == 0 ]] && [[ ! -e "$dst" || "$AIWS_DRY_RUN" == 1 ]]; then
        { aiws_run mkdir -p "$dst" && _git_skill_copy "$stage" "$dst" "$id"; } || rc=1
    fi
    [[ "$stage" != "$dir/$sub" ]] && rm -rf "$stage"
    [[ $rc == 0 ]] || return $rc
    if [[ "$AIWS_DRY_RUN" != 1 ]]; then
        mkdir -p "$(dirname "$state")"
        git -C "$dir" rev-parse --short=7 HEAD >"$state"
    fi
    log_ok "Skill $(_git_skill_name "$id") em $dst"
}
_git_skill_update() { _git_skill_install "$1"; }

# ------------------------------------------------------------------ subagente avulso de um repositório git
# Campos: source (repo https), agent_path (arquivo .md do agente no repo, com
# frontmatter name/description), target (diretório de agentes, ex.: ~/.claude/agents).
# Opcionais: ref (commit fixado), agent_format = md (padrão: cópia do arquivo) ou
# codex (converte para o TOML de agent role do Codex: name, description,
# developer_instructions; agentes que negam Write/Edit viram sandbox_mode = read-only).
_git_agent_name() { basename "${AIWS_T[$1.agent_path]:-}" .md; }
_git_agent_dst() {
    local ext=md; [[ "${AIWS_T[$1.agent_format]:-}" == codex ]] && ext=toml
    printf '%s/%s.%s' "$(_expand_home "${AIWS_T[$1.target]:-}")" "$(_git_agent_name "$1")" "$ext"
}
_git_agent_installed() {
    local dst state
    dst=$(_git_agent_dst "$1"); state="$(aiws_state_dir)/agents/$1.commit"
    [[ -f "$dst" ]] || return 1
    AIWS_DET_VER=$(cat "$state" 2>/dev/null || echo externo)
}
# agent_local = yes: agent_path é relativo a este repositório (integrations/agents/...),
# sem clone; a versão é o último commit que tocou o arquivo.
_git_agent_local() { [[ "${AIWS_T[$1.agent_local]:-}" == yes ]]; }
_git_agent_local_ver() {
    local v; v=$(git -C "$AIWS_ROOT" log -1 --format=%h -- "${AIWS_T[$1.agent_path]:-}" 2>/dev/null)
    printf '%s\n' "${v:-local}"
}
_git_agent_available() {
    if _git_agent_local "$1"; then _git_agent_local_ver "$1"; return; fi
    _git_skill_available "$1"
}
# Gera o arquivo final em stdout: md = cópia; codex = TOML de agent role
_git_agent_render() {
    local fmt="$1" file="$2" origin="$3"
    [[ "$fmt" == codex ]] || { cat "$file"; return; }
    python3 -I -c '
import json, re, sys
path, origin = sys.argv[1], sys.argv[2]
text = open(path, encoding="utf-8").read()
m = re.match(r"---\n(.*?)\n---\n?(.*)\Z", text, re.S)
if not m:
    sys.exit("frontmatter ausente em " + path)
fm, body = m.group(1), m.group(2).strip("\n")
def key(k):
    r = re.search(r"^" + k + r":[ \t]*(.*)$", fm, re.M)
    v = r.group(1).strip() if r else ""
    if len(v) >= 2 and v[0] == v[-1] and v[0] in "\"'\''":
        v = v[1:-1]
    return v
name, desc = key("name"), key("description")
if not name or not desc or not body.strip():
    sys.exit("name, description ou corpo vazio em " + path)
denied = {t.strip() for t in key("disallowedTools").split(",")}
readonly = {"Write", "Edit"} <= denied or re.search(r"^permission:\s*\n\s+edit:\s*deny", fm, re.M)
out = ["# Gerado pelo aiws a partir de " + origin + ". Não edite: reinstale com aiws.",
       "name = " + json.dumps(name, ensure_ascii=False),
       "description = " + json.dumps(desc, ensure_ascii=False)]
if readonly:
    out.append("sandbox_mode = \"read-only\"")
if "'\'''\'''\''" in body:
    out.append("developer_instructions = " + json.dumps(body + "\n", ensure_ascii=False))
else:
    out.append("developer_instructions = '\'''\'''\''\n" + body + "\n'\'''\'''\''")
print("\n".join(out))
' "$file" "$origin"
}
_git_agent_install() {
    local id="$1" src rel sub dir dst state fmt tmp ver
    src=${AIWS_T[$id.source]:-}; rel=${AIWS_T[$id.agent_path]:-}; sub=$(dirname "$rel"); fmt=${AIWS_T[$id.agent_format]:-}
    dst=$(_git_agent_dst "$id"); state="$(aiws_state_dir)/agents/$id.commit"
    if _git_agent_local "$id"; then
        dir="$AIWS_ROOT"; src="aiws"
        ver=$(_git_agent_local_ver "$id")
    else
        dir="$(aiws_cache_dir)/src/git-skill/$(printf '%s' "${src#*://}" | tr -c 'A-Za-z0-9._-' '_')"
        _git_shallow_fetch "$src" "$dir" "$sub" "${AIWS_T[$id.ref]:-}" || { log_error "Falha ao obter $src"; return 1; }
        if [[ "$AIWS_DRY_RUN" == 1 && ! -f "$dir/$rel" ]]; then
            printf '%s[dry-run]%s gerar %s (%s) a partir de %s/%s\n' "$C_BLUE" "$C_NC" "$dst" "${fmt:-md}" "$src" "$rel"
            return 0
        fi
        ver=$(git -C "$dir" rev-parse --short=7 HEAD)
    fi
    [[ -f "$dir/$rel" ]] || { log_error "Agente ausente em $src/$rel"; return 1; }
    tmp=$(mktemp) || return 1
    _git_agent_render "$fmt" "$dir/$rel" "$src/$rel@$ver" >"$tmp" ||
        { rm -f "$tmp"; log_error "Falha ao gerar $dst"; return 1; }
    if [[ -e "$dst" ]] && cmp -s "$tmp" "$dst"; then
        rm -f "$tmp"; log_ok "$dst já está atualizado"
    else
        if [[ -e "$dst" ]]; then
            # Só substitui sem perguntar o que o próprio aiws instalou
            if [[ ! -f "$state" ]]; then
                log_warn "$dst existe e não foi instalado pelo aiws."
                aiws_confirm "Substituir $dst (um backup será criado antes)?" review || { rm -f "$tmp"; return 2; }
            fi
            aiws_backup_path "$dst"
        fi
        aiws_run mkdir -p "$(dirname "$dst")" || { rm -f "$tmp"; return 1; }
        aiws_run cp "$tmp" "$dst" || { rm -f "$tmp"; return 1; }
        rm -f "$tmp"
    fi
    if [[ "$AIWS_DRY_RUN" != 1 ]]; then
        mkdir -p "$(dirname "$state")"
        printf '%s\n' "$ver" >"$state"
    fi
    log_ok "Agente $(_git_agent_name "$id") em $dst"
}
_git_agent_update() { _git_agent_install "$1"; }

# ------------------------------------------------------------------ assets do próprio repositório
_asset_installed() {
    local src dst
    src="$AIWS_ROOT/${AIWS_T[$1.asset]:-}"; dst=$(_expand_home "${AIWS_T[$1.target]:-}")
    [[ -e "$dst" ]] || return 1
    if [[ -d "$src" ]]; then diff -rq "$src" "$dst" >/dev/null 2>&1 || { AIWS_DET_VER="modificado"; return 0; }
    else cmp -s "$src" "$dst" || { AIWS_DET_VER="modificado"; return 0; }; fi
    AIWS_DET_VER="$(git -C "$AIWS_ROOT" log -1 --format=%h -- "${AIWS_T[$1.asset]:-}" 2>/dev/null || echo repo)"
}
_asset_available() { git -C "$AIWS_ROOT" log -1 --format=%h -- "${AIWS_T[$1.asset]:-}" 2>/dev/null; }
_asset_install() {
    local id="$1" src dst mode
    src="$AIWS_ROOT/${AIWS_T[$id.asset]:-}"; dst=$(_expand_home "${AIWS_T[$id.target]:-}"); mode=${AIWS_T[$id.mode]:-0755}
    [[ -e "$src" ]] || { log_error "Asset ausente no repositório: $src"; return 1; }
    if [[ -e "$dst" ]]; then
        if { [[ -d "$src" ]] && diff -rq "$src" "$dst" >/dev/null 2>&1; } || cmp -s "$src" "$dst" 2>/dev/null; then
            log_ok "$dst já está idêntico ao asset do repositório"; return 0
        fi
    fi
    if [[ "${AIWS_T[$id.kind]:-}" == skill && -d "$src" ]]; then
        aiws_skill_scan "$src" "$(basename "$dst")" || return $?
    fi
    if [[ -e "$dst" ]]; then
        log_warn "$dst existe e difere do asset do repositório."
        aiws_confirm "Substituir $dst (um backup será criado antes)?" review || return 2
        aiws_backup_path "$dst"
    fi
    if [[ -d "$src" ]]; then
        aiws_run mkdir -p "$dst"
        aiws_run cp -a "$src/." "$dst/"
    else
        aiws_run mkdir -p "$(dirname "$dst")"
        aiws_run install -m "$mode" "$src" "$dst"
    fi
}
_asset_update() { _asset_install "$1"; }

# ------------------------------------------------------------------ instaladores custom (installers/*.sh)
_custom_run() {
    local id="$1" action="$2" script
    script="$AIWS_ROOT/${AIWS_T[$id.installer]:-}"
    [[ -x "$script" ]] || { log_error "Instalador custom inexistente ou não executável: $script"; return 1; }
    AIWS_TOOL_ID="$id" AIWS_ROOT="$AIWS_ROOT" AIWS_DRY_RUN="$AIWS_DRY_RUN" AIWS_YES="$AIWS_YES" \
        AIWS_NON_INTERACTIVE="$AIWS_NON_INTERACTIVE" AIWS_LOG_FILE="$AIWS_LOG_FILE" AIWS_VERBOSE="$AIWS_VERBOSE" \
        bash "$script" "$action"
}
_custom_installed() {
    local out; out=$(_custom_run "$1" installed 2>/dev/null) || return 1
    AIWS_DET_VER="$out"
}
_custom_available() { _custom_run "$1" available 2>/dev/null; }
_custom_install() { _custom_run "$1" install; }
_custom_update() { _custom_run "$1" update; }

# ------------------------------------------------------------------ manual (sem método verificável)
_manual_installed() { return 1; }
_manual_available() { return 0; }
_manual_install() {
    log_warn "${AIWS_T[$1.name]:-}: sem método de instalação verificável para Arch Linux."
    log_warn "Motivo: ${AIWS_T[$1.notes]:-"—"}"
    log_warn "Procedimento manual: ${AIWS_T[$1.recovery]:-"consulte ${AIWS_T[$1.source]:-}"}"
    return 3
}
_manual_update() { _manual_install "$1"; }

# ==============================================================================
# API de alto nível
# ==============================================================================

# Estado de uma ferramenta: define AIWS_DET_VER e AIWS_DET_HOW
# Retorna 0 se instalada (por qualquer método).
declare -gA AIWS_DET_CACHE=()

# Detecta várias ferramentas em paralelo e guarda em cache (usado por list/status/report).
# Sondas lentas (ex.: CLIs que checam atualização no --version) deixam de somar tempo.
aiws_detect_parallel() {
    local tmp id
    tmp=$(mktemp -d)
    for id in "$@"; do
        ( if aiws_tool_detect "$id"; then printf '1\t%s\t%s' "$AIWS_DET_HOW" "$AIWS_DET_VER"; else printf '0\t\t'; fi >"$tmp/$id" ) &
    done
    wait
    for id in "$@"; do [[ -f "$tmp/$id" ]] && AIWS_DET_CACHE[$id]=$(<"$tmp/$id"); done
    rm -rf "$tmp"
}

aiws_tool_detect() {
    local id="$1" m b found="" out bd
    m=${AIWS_T[$id.method]:-}
    AIWS_DET_VER=""; AIWS_DET_HOW=""
    if [[ -n "${AIWS_DET_CACHE[$id]+x}" ]]; then
        local hit
        IFS=$'\t' read -r hit AIWS_DET_HOW AIWS_DET_VER <<<"${AIWS_DET_CACHE[$id]}"
        [[ "$hit" == 1 ]]; return
    fi
    if "_${m}_installed" "$id" 2>/dev/null; then
        AIWS_DET_HOW="$m"
    elif [[ "${AIWS_T[$id.status]:-}" == deprecated ]]; then
        # Obsoletos costumam compartilhar o 'bin' com o substituto (ex.: kimi-cli-legacy x kimi-code,
        # ambos 'kimi'): detectar só pelo método gerenciado, senão o substituto vira falso positivo.
        return 1
    else
        # 'bin' aceita lista (ex.: "zeditor, zed"): qualquer um no PATH conta como instalado
        for b in ${AIWS_T[$id.bin]:+${AIWS_T[$id.bin]//,/ }}; do
            aiws_has "$b" && { found=$b; break; }
        done
        if [[ -n "$found" ]]; then
            AIWS_DET_HOW="externo:$(command -v "$found")"
        else
            bd=$(_expand_home "${AIWS_T[$id.bin_dir]:-}")
            [[ -n "$bd" ]] || return 1
            for b in ${AIWS_T[$id.bin]:+${AIWS_T[$id.bin]//,/ }}; do
                [[ -x "$bd/$b" ]] && { AIWS_DET_HOW="externo:$bd/$b (fora do PATH)"; return 0; }
            done
            return 1
        fi
    fi
    if [[ -z "$AIWS_DET_VER" || "$m" == vendor_script || "$m" == manual ]]; then
        if out=$(aiws_probe "${AIWS_T[$id.verify]:-}"); then
            AIWS_DET_VER=$(aiws_extract_version "$out")
        elif [[ -n "$found" && "${AIWS_T[$id.verify]:-}" != "$found --version" ]] && out=$(aiws_probe "$found --version"); then
            AIWS_DET_VER=$(aiws_extract_version "$out")
        fi
    fi
    return 0
}

aiws_tool_available() {
    local m; m=${AIWS_T[$1.method]:-}
    "_${m}_available" "$1" 2>/dev/null || true
}

# Verifica requisitos, dependências e conflitos. Ecoa o motivo do bloqueio.
aiws_tool_blocked() {
    local id="$1" r dep c
    for r in ${AIWS_T[$id.requires]:+${AIWS_T[$id.requires]//,/ }}; do
        aiws_requirement_ok "$r" || { echo "requisito não satisfeito: $r"; return 0; }
    done
    for dep in ${AIWS_T[$id.depends]:+${AIWS_T[$id.depends]//,/ }}; do
        aiws_tool_detect "$dep" || { echo "depende de '$dep' (não instalado)"; return 0; }
    done
    for c in ${AIWS_T[$id.conflicts]:+${AIWS_T[$id.conflicts]//,/ }}; do
        [[ -n "${AIWS_T[$c.name]+x}" ]] || continue
        local cm; cm=${AIWS_T[$c.method]:-}
        "_${cm}_installed" "$c" 2>/dev/null && { echo "conflita com '$c' (já instalado)"; return 0; }
    done
    return 1
}

# Resultado por ferramenta (para relatório): ok | skipped | already | failed | blocked | manual
declare -gA AIWS_RESULT=() AIWS_RESULT_MSG=()

aiws_tool_install() {
    local id="$1" m why rc
    m=${AIWS_T[$id.method]:-}
    log_section "${AIWS_T[$id.name]:-} [$id]"
    if aiws_tool_detect "$id"; then
        log_ok "Já instalado (${AIWS_DET_HOW}, versão ${AIWS_DET_VER:-?}). Nada a fazer."
        AIWS_RESULT[$id]=already; AIWS_RESULT_MSG[$id]="${AIWS_DET_VER:-}"
        return 0
    fi
    if why=$(aiws_tool_blocked "$id"); then
        log_warn "Pulado: $why"
        AIWS_RESULT[$id]=blocked; AIWS_RESULT_MSG[$id]="$why"
        [[ "$AIWS_STRICT" == 1 ]] && return 1
        return 0
    fi
    # Integrações que alteram configuração pessoal nunca são aceitas só por --yes/--all
    if [[ "${AIWS_T[$id.modifies_config]:-}" == yes ]]; then
        log_warn "Esta etapa altera configurações pessoais: ${AIWS_T[$id.description]:-}"
        if [[ "${AIWS_MENU_APPROVED:-0}" == 1 ]]; then
            log_debug "marcado nas caixas de seleção: $id"
        elif ! aiws_confirm "Aplicar ${AIWS_T[$id.name]:-}? (backup automático antes de sobrescrever)" review; then
            AIWS_RESULT[$id]=skipped; AIWS_RESULT_MSG[$id]="altera config: requer confirmação interativa"
            return 0
        fi
        AIWS_BACKUP_TS="${AIWS_BACKUP_TS:-$(date +%Y%m%d-%H%M%S)}"; export AIWS_BACKUP_TS
    fi
    [[ "${AIWS_T[$id.auth]:-}" == manual ]] && log_info "Após instalar, autentique manualmente: ${AIWS_T[$id.auth_hint]:-"execute '${AIWS_T[$id.bin]:-}' e siga o login"}"
    "_${m}_install" "$id"; rc=$?
    case $rc in
        0)
            if [[ "$AIWS_DRY_RUN" == 1 ]]; then AIWS_RESULT[$id]=planned
            elif aiws_tool_detect "$id"; then
                AIWS_RESULT[$id]=ok; AIWS_RESULT_MSG[$id]="${AIWS_DET_VER:-}"
                _record_install "$id" "$AIWS_DET_VER"
                log_ok "${AIWS_T[$id.name]:-} instalado (${AIWS_DET_VER:-versão não detectada})"
            else
                AIWS_RESULT[$id]=failed; AIWS_RESULT_MSG[$id]="instalado mas não verificável: ${AIWS_T[$id.verify]:-}"
                log_warn "Instalação concluída, mas '${AIWS_T[$id.verify]:-}' não respondeu. Abra um novo shell (PATH) e rode 'aiws verify $id'."
            fi ;;
        2) AIWS_RESULT[$id]=skipped; AIWS_RESULT_MSG[$id]="não confirmado" ;;
        3) AIWS_RESULT[$id]=manual; AIWS_RESULT_MSG[$id]="${AIWS_T[$id.notes]:-}" ;;
        *)
            AIWS_RESULT[$id]=failed; AIWS_RESULT_MSG[$id]="código $rc"
            log_error "Falha ao instalar $id. Recuperação: ${AIWS_T[$id.recovery]:-"veja docs/troubleshooting.md"}"
            [[ "$AIWS_STRICT" == 1 ]] && return 1 ;;
    esac
    return 0
}

aiws_tool_update() {
    local id="$1" m rc
    m=${AIWS_T[$id.method]:-}
    log_section "Atualizar ${AIWS_T[$id.name]:-} [$id]"
    if ! aiws_tool_detect "$id"; then
        log_info "Não instalado — use 'aiws install $id'."
        AIWS_RESULT[$id]=skipped; AIWS_RESULT_MSG[$id]="não instalado"; return 0
    fi
    if [[ "$AIWS_DET_HOW" == externo:* && "$m" != vendor_script ]]; then
        log_warn "Instalado fora do método gerenciado (${AIWS_DET_HOW#externo:}). Não será tocado."
        AIWS_RESULT[$id]=skipped; AIWS_RESULT_MSG[$id]="instalação externa"; return 0
    fi
    "_${m}_update" "$id"; rc=$?
    case $rc in
        0) if [[ "$AIWS_DRY_RUN" == 1 ]]; then AIWS_RESULT[$id]=planned
           else AIWS_RESULT[$id]=ok; aiws_tool_detect "$id"; AIWS_RESULT_MSG[$id]="${AIWS_DET_VER:-}"; fi ;;
        2) AIWS_RESULT[$id]=skipped; AIWS_RESULT_MSG[$id]="não confirmado" ;;
        4) AIWS_RESULT[$id]=system; AIWS_RESULT_MSG[$id]="atualize com pacman -Syu / AUR helper" ;;
        *) AIWS_RESULT[$id]=failed; AIWS_RESULT_MSG[$id]="código $rc"; [[ "$AIWS_STRICT" == 1 ]] && return 1 ;;
    esac
    return 0
}
