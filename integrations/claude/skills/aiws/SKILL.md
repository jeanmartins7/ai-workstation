---
name: aiws
description: Operar a AI Workstation via CLI `aiws` — verificar pré-requisitos, listar/instalar/atualizar/diagnosticar ferramentas de IA (Claude Code, Codex, Gemini, OpenCode, Spec Kit, RTK, context-mode etc.) no Linux (Arch, Debian/Ubuntu, Fedora). Use quando o usuário pedir para instalar, atualizar, verificar ou diagnosticar ferramentas de IA da máquina, ou perguntar o que está instalado.
---

# aiws — AI Workstation

`aiws` é o instalador declarativo desta máquina. Catálogo: `config/tools.ini` no repositório do aiws
(`readlink -f "$(command -v aiws)"` mostra onde ele está).

## Regras ao operar

- Comece SEMPRE com comandos somente leitura: `aiws status`, `aiws list`, `aiws preflight`, `aiws doctor`.
- Antes de qualquer `install`/`update`, rode o mesmo comando com `--dry-run` e mostre o plano ao usuário.
- Instale por id (`aiws install codex`), nunca `--all` sem pedido explícito.
- Não use `sudo npm`, `sudo pip`, `pacman -Sy` isolado, `apt update`/`dnf` por conta própria nem `nvm use`/`nvm alias`. O Node é do usuário.
- Itens AUR e integrações que alteram `~/.claude`, `~/.codex` etc. pedem confirmação humana.
  Não tente contornar com `--yes`, porque não vai funcionar.
- Nunca leia, imprima ou copie tokens, `~/.claude/.credentials.json`, `~/.aws/credentials` ou variáveis `*_API_KEY`.
- Logins (`claude`, `codex`, `gh auth login`, `aws sso login`) são feitos pelo usuário. Sugira o comando com prefixo `!`.

## Comandos

| Objetivo | Comando |
|---|---|
| Estado geral | `aiws status` |
| Pré-requisitos | `aiws preflight` |
| Ferramentas e versões disponíveis | `aiws list --remote` |
| Plano de instalação | `aiws install <id...> --dry-run` |
| Instalar | `aiws install <id...>` |
| Atualizar gerenciadas | `aiws update [--dry-run]` |
| Verificar binários | `aiws verify [id...]` |
| Diagnóstico | `aiws doctor` |
| Relatório Markdown | `aiws report` |
| Sugestões de novas ferramentas | `aiws discover` |

Códigos de saída: 0 = ok; 1 = falha/problemas encontrados; 2 = cancelado ou uso inválido.

## Interpretar `aiws list`

- `instalado`: gerenciado pelo método do catálogo.
- `externo`: binário presente, instalado por outro meio. O aiws não reinstala nem atualiza esses itens.
- `ausente`: não encontrado. `obsoleto`: substituído (ex.: `kimi-cli-legacy` → `kimi-code`).

## Problemas comuns

Consulte `docs/troubleshooting.md` do repositório. Os casos mais frequentes são:
binário fora do PATH (`~/.local/bin`, `~/.opencode/bin`, `~/.kimi-code/bin`), Node < 22,
`pipx` ausente (pacote `python-pipx` no Arch, `pipx` no Debian/Fedora) e `rtk` homônimo (`rtk gain` deve funcionar).
