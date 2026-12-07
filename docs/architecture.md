# Arquitetura

## Fluxo de `aiws install`

```
parse_args → load_defaults → catálogo (tools.ini + tools.d + ~/.config/aiws/tools.d)
  → seleção (ids | --only | --category | --profile | --all) − --exclude
  → ordenação por 'depends'
  → preflight (pré-requisitos)
  → plano impresso → confirmação global
  → para cada ferramenta:
       detectar (método gerenciado → binário no PATH → bin_dir)  ── instalado? → "already"
       bloqueios (requires / depends / conflicts)                ── bloqueado? → "blocked" (--strict aborta)
       modifies_config? → confirmação humana obrigatória
       adaptador._<method>_install
       re-detectar → registrar em installs.tsv
  → resumo
```

## Módulos

| Arquivo | Responsabilidade |
|---|---|
| `lib/common.sh` | logging com redação de segredos, `aiws_run` (único ponto de execução; respeita `--dry-run`), `aiws_confirm` (níveis `safe`/`review`), diretórios XDG |
| `lib/detection.sh` | `aiws_version_ge` (semântico), `aiws_probe` (executa `verify` sem shell e com timeout), pré-requisitos, gerenciador do Node |
| `lib/catalog.sh` | parser INI sem `eval`, validação, seleção |
| `lib/downloads.sh` | downloads só HTTPS (inclusive redirecionamentos), SHA-256, checagem de tar, backups |
| `lib/adapters.sh` | adaptadores por método + API `aiws_tool_detect/install/update` + detecção paralela |
| `lib/reporting.sh` | tabela, resumo, relatório Markdown |
| `lib/distro.sh` | detecção da família (`/etc/os-release` lido como dado, `AIWS_DISTRO` como override) e fachada `pkg_*` |
| `lib/pkg/{arch,debian,fedora}.sh` | backends do método `system` (pacman+AUR, apt, dnf) |
| `lib/discovery.sh` | descoberta somente leitura (npm, AUR, PyPI, GitHub) |
| `lib/ui.sh` | caixas de seleção do `install` (ferramentas, depois provedores) |

## Adaptadores

| `method` | Instala | Detecta | Atualiza |
|---|---|---|---|
| `system` | pacote da distro via `lib/pkg/<família>.sh`: Arch `sudo pacman -S --needed` (sem `-y`; avisa se há atualizações pendentes; `pkg_aur` exibe metadados e PKGBUILD, exige revisão e chama `paru`/`yay` sem `--noconfirm`), Debian `sudo apt-get install --no-install-recommends`, Fedora `sudo dnf install`. Sem pacote para a distro: `manual` + `install_hint` | `pacman -Q` / `dpkg-query -W` / `rpm -q` | orienta a atualização do sistema inteiro |
| `npm` | `npm install -g` (recusa prefixo não gravável; `asdf reshim` se aplicável) | `npm ls -g --json` | compara com `npm view` |
| `pipx` | `pipx install` | `pipx list --json` | `pipx upgrade` |
| `uv_tool` | `uv tool install` | `uv tool list` | `uv tool upgrade` |
| `vendor_script` | baixa o instalador oficial via HTTPS, guarda cópia + SHA-256, oferece leitura, executa sem sudo | binário | comando `update` do catálogo ou reexecução |
| `claude_plugin` | `claude plugin marketplace add` + `claude plugin install` (com backup) | `claude plugin list` | `claude plugin update` se existir |
| `codex_plugin` | `codex plugin marketplace add` + `codex plugin add` (com backup) | cache em `~/.codex/plugins/cache` ou `codex plugin list -m` | `codex plugin marketplace upgrade` + `codex plugin add` |
| `agy_plugin` | `agy plugin install` (com backup de `~/.gemini/config`); com `plugin_path`, clone raso/esparso e instala o subdiretório | `~/.gemini/config/plugins/<pkg>/plugin.json` ou `agy plugin list` | `agy plugin install` |
| `claude_mcp` | `claude mcp add --scope user <mcp_name> -- <mcp_command>` ou, com `mcp_url`, `claude mcp add --scope user --transport http <mcp_name> <mcp_url>` (backup de `~/.claude.json`) | `mcpServers` em `~/.claude.json` | — (`npx ...@latest`) |
| `agy_mcp` | `agy mcp add <mcp_name> -- <mcp_command>` (backup de `mcp_config.json`) | `mcpServers` em `~/.gemini/config/mcp_config.json` | — (`npx ...@latest`) |
| `git_skill` | clone raso/esparso de `source` (no commit `ref`, se houver), copia `skill_path` para `target/<nome>` (backup + revisão se não foi o aiws) | `target/<nome>/SKILL.md` + commit em `<state>/skills/<id>.commit` | reinstala do HEAD ou de `ref` |
| `git_agent` | clone raso/esparso de `source` no commit `ref`; copia `agent_path` (`.md`) para `target/<nome>.md` ou, com `agent_format = codex`, converte para `target/<nome>.toml` (agent role do Codex) | arquivo em `target` + commit em `<state>/agents/<id>.commit` | regenera de `ref` |
| `asset` | copia arquivo/diretório do repo; se o destino difere, backup + revisão | comparação byte a byte | idem |
| `custom` | `installers/<cat>/<x>.sh install` | `... installed` | `... update` |
| `manual` | apenas registra a limitação e o procedimento | binário | — |

Códigos de retorno dos adaptadores: `0` ok, `1` falha, `2` não confirmado, `3` manual, `4` gerenciado pelo sistema.

## Campos do catálogo

| Campo | Obrigatório | Descrição |
|---|---|---|
| `name`, `description` | sim | identificação |
| `category` | sim | `ai_agents`, `ide`, `specification`, `node`, `python`, `utilities`, `integrations`, `assets` (livre) |
| `kind` | sim | `cli`, `ide`, `extension`, `plugin`, `sdk`, `utility`, `skill` |
| `method` | sim | ver tabela acima |
| `package` | por método | nome no npm/PyPI ou `plugin@marketplace` |
| `pkg_arch`, `pkg_aur`, `pkg_debian`, `pkg_fedora` | `system` (ao menos um) | pacote(s) por família, separados por espaço (`pkg_debian = rustc cargo`). No Arch, `pkg_arch` fora dos repositórios sincronizados cai em `pkg_aur` |
| `install_hint` | não (`system`) | alternativa oficial mostrada quando a distro não tem pacote ou o pacote falta nos repositórios |
| `source` | sim | origem oficial (`https://`, `aur:<pkg>` ou `repo:<repo>/<pkg>`) |
| `docs` | não | documentação oficial |
| `bin`, `bin_dir` | não | executável(is), separados por vírgula, e diretório fora do PATH onde o instalador grava |
| `verify` | sim | comando de verificação; dividido em argv **sem shell** (`~` expandido) |
| `update` | não | comando de atualização (`vendor_script`); `reinstall` = rodar o instalador de novo |
| `requires` | não | pré-requisitos: `node>=22`, `python>=3.11`, `npm`, `pipx`, `uv`, `curl` ou qualquer comando |
| `depends` | não | ids do catálogo que precisam estar instalados |
| `conflicts` | não | ids mutuamente exclusivos |
| `arch_support` | sim | `native`, `aur`, `vendor-linux`, `portable`, `unsupported` (nível de suporte no Arch; informativo) |
| `auth`, `auth_hint` | não | `manual` quando exige login do usuário |
| `integrations` | não | agentes/ferramentas com que integra (informativo) |
| `priority` | sim | `required`, `recommended`, `optional` |
| `profiles` | não | perfis de `AIWS_PROFILES` (`lib/catalog.sh`): core, ia, ide, backend, golang, rust, frontend, mobile, devops, security, proxmox, writes, science, models-3d, gamedev, proxy. `full` é implícito e o `validate` o rejeita aqui |
| `mcp_name`, `mcp_command` | `claude_mcp`/`agy_mcp` | nome do servidor MCP e argv (sem shell) |
| `mcp_url` | não (`claude_mcp`) | URL `https://` de um servidor MCP remoto (transporte HTTP), no lugar de `mcp_command`; o `validate` exige exatamente um dos dois e rejeita `mcp_url` em `agy_mcp` |
| `skill_path`, `target` | `git_skill` | diretório da skill no repositório e diretório de skills do agente |
| `skill_name`, `ref` | não (`git_skill`) | nome do diretório de destino (padrão: basename de `skill_path`) e commit SHA-1 fixado (padrão: HEAD) |
| `skill_include` | não (`git_skill`) | caminhos relativos a `skill_path`, separados por espaço, que são copiados (padrão: tudo). Com `skill_path = .` (skill na raiz do repositório) o clone é completo e `skill_name` é obrigatório; `..` e caminhos absolutos são rejeitados |
| `plugin_path` | não (`agy_plugin`) | subdiretório do plugin dentro de `source` (`.` = raiz do repositório, clone completo); com `ref`, o clone fica nesse commit |
| `plugin_overlay` | não (`agy_plugin`, exige `plugin_path`) | pares `<caminho no plugin>=<diretório do repositório aiws>`, separados por espaço: o aiws copia o plugin para `~/.cache/aiws/stage/<id>` (sem `.git`), troca cada caminho pelo diretório local e instala essa cópia. O clone fixado não muda. Caminhos absolutos ou com `..` são rejeitados |
| `agent_path`, `target` | `git_agent` | arquivo `.md` do agente no repositório (frontmatter `name`, `description`) e diretório de agentes |
| `skill_strip_keys` | não (`git_skill`) | chaves do frontmatter do `SKILL.md`, separadas por espaço, removidas da cópia instalada (ex.: `allowed-tools`, que pré-aprova ferramentas). O clone fica intacto; `name` e `description` não podem ser removidas |
| `agent_local` | não (`git_agent`) | `yes`: `agent_path` é relativo a este repositório (`integrations/agents/...`), sem clone; a versão é o último commit que tocou o arquivo |
| `agent_format` | não (`git_agent`) | `md` (padrão, cópia) ou `codex` (TOML com `developer_instructions`; agente que nega Write/Edit ganha `sandbox_mode = "read-only"`) |
| `modifies_config` | não | `yes` exige confirmação interativa, nunca aceita só com `--yes` |
| `status` | não | `deprecated` exclui de `--all` |
| `alternatives` | não | pacotes equivalentes conhecidos (evita sugestões duplicadas na descoberta) |
| `notes`, `recovery` | não | limitações e procedimento de recuperação |
| `installer`, `asset`, `target`, `mode`, `marketplace`, `script_args` | por método | parâmetros específicos |

## Decisões

- **INI e não YAML**: o parser roda em bash puro, sem `yq` ou PyYAML, e nunca executa o conteúdo.
  O Python do sistema é usado apenas para ler JSON de APIs.
- **Um único executável**: subcomandos compartilham estado (catálogo, pré-requisitos e cache de
  detecção) e evitam duplicação entre `install.sh`, `update.sh` etc.
- **Instalações externas são respeitadas**: um binário encontrado no PATH conta como instalado.
  O aiws não reinstala nem atualiza o que não instalou. A exceção são os `vendor_script` com
  autoatualização própria, como `claude update`.
- **Detecção paralela** em `list`/`status`/`report`: alguns CLIs demoram vários segundos no `--version`.

### Métodos legados

`method = pacman | aur | arch` com `package` ainda carrega (drop-ins antigos em
`~/.config/aiws/tools.d/`): vira `system` com `pkg_arch`/`pkg_aur` e o `validate` avisa.
