#!/usr/bin/env bash
# shellcheck shell=bash
# ==============================================================================
# aiws - descoberta de ferramentas novas e sinais de descontinuação
#
# A descoberta SOMENTE LÊ metadados públicos (npm registry, AUR RPC, PyPI JSON,
# GitHub API) e gera sugestões para revisão humana. Nada encontrado aqui é
# baixado, instalado ou executado. Existência de um repositório/pacote não é
# prova de que o projeto seja oficial, ativo ou seguro.
# ==============================================================================

[[ -n "${_AIWS_DISCOVERY_LOADED:-}" ]] && return 0
_AIWS_DISCOVERY_LOADED=1

# Pacotes conhecidos do catálogo (para não sugerir o que já existe)
_known_packages() {
    local id
    for id in "${AIWS_TOOL_IDS[@]}"; do
        printf '%s\n%s\n' "${AIWS_T[$id.package]:-}" "${AIWS_T[$id.alternatives]:+${AIWS_T[$id.alternatives]//,/$'\n'}}"
        printf '%s\n' ${AIWS_T[$id.pkg_arch]:-} ${AIWS_T[$id.pkg_aur]:-}
    done | sed -e 's/^ *//' -e 's/ *$//' -e '/^$/d' | sort -u
}

# Sinais de descontinuação para itens do catálogo
_discovery_deprecations() {
    local id m pkg src
    for id in "${AIWS_TOOL_IDS[@]}"; do
        m=${AIWS_T[$id.method]:-}; pkg=${AIWS_T[$id.package]:-}; src=${AIWS_T[$id.source]:-}
        [[ "${AIWS_T[$id.status]:-}" == deprecated ]] && echo "| $id | catálogo | marcado como obsoleto: ${AIWS_T[$id.notes]:-} |"
        case "$m" in
            npm)
                local dep; dep=$(npm view "$pkg" deprecated 2>/dev/null)
                [[ -n "$dep" ]] && echo "| $id | npm | $(_md_escape "$dep") |" ;;
            system)
                pkg=${AIWS_T[$id.pkg_aur]:-}
                [[ -n "$pkg" ]] && aiws_fetch "https://aur.archlinux.org/rpc/v5/info?arg%5B%5D=$pkg" 2>/dev/null | python3 -c '
import json,sys
r=json.load(sys.stdin)["results"]
if r:
    r=r[0]; s=[]
    if not r.get("Maintainer"): s.append("pacote AUR órfão")
    if r.get("OutOfDate"): s.append("marcado como desatualizado no AUR")
    if s: print("| %s | AUR | %s |" % (sys.argv[1], "; ".join(s)))' "$id" 2>/dev/null ;;
        esac
        if [[ "$src" =~ ^https://github\.com/([^/]+/[^/#?]+) ]]; then
            local repo="${BASH_REMATCH[1]%.git}"
            aiws_fetch "https://api.github.com/repos/$repo" 2>/dev/null | python3 -c '
import json,sys
d=json.load(sys.stdin)
if d.get("archived"): print("| %s | GitHub | repositório %s arquivado |" % (sys.argv[1], sys.argv[2]))' "$id" "$repo" 2>/dev/null
        fi
    done
}

# Duplicatas: mesmo binário ou conflitos declarados
_discovery_duplicates() {
    local id b
    declare -A seen=()
    for id in "${AIWS_TOOL_IDS[@]}"; do
        b=${AIWS_T[$id.bin]:-}; [[ -z "$b" ]] && continue
        if [[ -n "${seen[$b]:-}" ]]; then echo "| ${seen[$b]}, $id | mesmo executável \`$b\` |"; else seen[$b]=$id; fi
    done
    for id in "${AIWS_TOOL_IDS[@]}"; do
        [[ -n "${AIWS_T[$id.conflicts]:-}" ]] && echo "| $id, ${AIWS_T[$id.conflicts]:-} | conflito declarado (instalar apenas um) |"
        [[ -n "${AIWS_T[$id.alternatives]:-}" ]] && echo "| $id | alternativas conhecidas fora do catálogo: ${AIWS_T[$id.alternatives]:-} |"
    done
}

# Candidatas: buscas nas fontes listadas em config/discovery.ini
_discovery_candidates() {
    local known line kind query
    known=$(_known_packages)
    [[ -r "$AIWS_ROOT/config/discovery.ini" ]] || return 0
    while IFS= read -r line; do
        [[ "$line" =~ ^[[:space:]]*(npm|aur)[[:space:]]*=[[:space:]]*(.+)$ ]] || continue
        kind="${BASH_REMATCH[1]}"; query="${BASH_REMATCH[2]}"
        # Busca no AUR só faz sentido no Arch
        [[ "$kind" == aur && "${AIWS_DISTRO_FAMILY:-}" != arch ]] && continue
        case "$kind" in
            npm)
                aiws_fetch "https://registry.npmjs.org/-/v1/search?size=15&text=$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))' "$query")" 2>/dev/null |
                    python3 -c '
import json,sys
known=set(sys.argv[2].split())
for o in json.load(sys.stdin).get("objects",[]):
    p=o["package"]
    if p["name"] in known: continue
    pub=(p.get("publisher") or {}).get("username","?")
    desc=(p.get("description") or "").replace("|","/")[:90]
    print("| %s | npm (%s) | %s | %s | https://www.npmjs.com/package/%s |" % (p["name"], sys.argv[1], pub, desc, p["name"]))' "$query" "$known" 2>/dev/null ;;
            aur)
                aiws_fetch "https://aur.archlinux.org/rpc/v5/search/$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))' "$query")?by=name-desc" 2>/dev/null |
                    python3 -c '
import json,sys
known=set(sys.argv[2].split())
rs=sorted(json.load(sys.stdin).get("results",[]), key=lambda r:-r["NumVotes"])[:15]
for r in rs:
    if r["Name"] in known: continue
    desc=(r.get("Description") or "").replace("|","/")[:90]
    print("| %s | AUR (%s) | %s | %s | https://aur.archlinux.org/packages/%s |" % (r["Name"], sys.argv[1], r.get("Maintainer") or "ÓRFÃO", desc, r["Name"]))' "$query" "$known" 2>/dev/null ;;
        esac
    done <"$AIWS_ROOT/config/discovery.ini"
}

aiws_discovery_markdown() {
    echo "## Descoberta (revisão humana obrigatória)"
    echo
    echo "> Sugestões geradas a partir de metadados públicos. Nada foi instalado ou executado."
    echo "> Para adotar uma ferramenta, confirme a origem oficial e adicione um arquivo em \`config/tools.d/\`."
    echo
    echo "### Ferramentas candidatas"
    echo
    echo "| Pacote | Fonte (consulta) | Publicador/Mantenedor | Descrição | Link |"
    echo "|---|---|---|---|---|"
    _discovery_candidates
    echo
    echo "### Descontinuadas ou com sinais de abandono"
    echo
    echo "| ID | Fonte | Sinal |"
    echo "|---|---|---|"
    _discovery_deprecations
    echo
    echo "### Duplicadas"
    echo
    echo "| IDs | Motivo |"
    echo "|---|---|"
    _discovery_duplicates
    echo
    echo "### Alternativas incompatíveis"
    echo
    echo "| ID | Situação |"
    echo "|---|---|"
    local id
    for id in "${AIWS_TOOL_IDS[@]}"; do
        [[ "${AIWS_T[$id.arch_support]:-}" == unsupported ]] && echo "| $id | $(_md_escape "${AIWS_T[$id.notes]:-}") |"
    done
}
