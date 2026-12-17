# Ferramentas suportadas

Verificado em **2026-10-28** contra o registro npm, PyPI, AUR RPC, os repositórios oficiais
do Arch e os scripts de instalação publicados por cada fornecedor. Versões mudam: use
`aiws list --remote` para o estado atual.

## Agentes de programação (CLI)

| id | Ferramenta | Método | Origem | Observação |
|---|---|---|---|---|
| claude-code | Claude Code | instalador oficial | `https://claude.ai/install.sh` | binário nativo com checksum no manifesto; `claude update` |
| codex | OpenAI Codex CLI | npm | `@openai/codex` | |
| gemini-cli | Gemini CLI | npm | `@google/gemini-cli` | |
| copilot-cli | GitHub Copilot CLI | npm | `@github/copilot` | também há `curl https://gh.io/copilot-install`; requer assinatura |
| opencode | OpenCode | instalador oficial | `https://opencode.ai/install` | grava em `~/.opencode/bin` |
| cursor-cli | Cursor CLI | instalador oficial | `https://cursor.com/install` | binário `cursor-agent` (e `agent`) |
| antigravity-cli | Google Antigravity CLI | instalador oficial | `https://antigravity.google/cli/install.sh` | comando `agy`; AUR `antigravity-cli` como alternativa |
| kimi-code | Kimi Code CLI | instalador oficial | `https://code.kimi.com/kimi-code/install.sh` | substitui o `kimi-cli` legado; npm `@moonshot-ai/kimi-code` como alternativa |
| kimi-cli-legacy | Kimi CLI (legado) | uv | `kimi-cli` (PyPI) | **obsoleto** segundo o upstream; só detecção |
| devin-cli | Devin CLI | tarball + SHA-256 | `https://static.devin.ai/cli/current/manifest.json` | instalação controlada pelo aiws, mais o wrapper |
| kiro-cli | Kiro CLI | AUR | `kiro-cli` | comunidade |

## IDEs e editores

| id | Ferramenta | Método | Pacote | Licença/observação |
|---|---|---|---|---|
| vscode-oss | Code - OSS | pacman | `extra/code` | MIT; Open VSX |
| vscode | VS Code (Microsoft) | repo configurado ou AUR | `visual-studio-code-bin` | proprietária; conflita com `code` |
| vscodium | VSCodium | AUR | `vscodium-bin` | MIT |
| cursor-ide | Cursor | repo configurado ou AUR | `cursor-bin` | proprietária |
| antigravity-ide | Google Antigravity IDE | AUR | `antigravity-ide` | há também o pacote AUR `antigravity`: revise ambos e instale só um |
| zed | Zed | pacman | `extra/zed` | o pacote fornece `zeditor`; o script do site fornece `zed` |
| kiro-ide | Kiro IDE | AUR | `kiro-ide` | |
| windsurf | Windsurf | **manual** | — | sem pacote no Arch/AUR na data da verificação; o fornecedor publica builds para Debian/Ubuntu e tarball |

## Especificação

| id | Ferramenta | Método | Pacote |
|---|---|---|---|
| spec-kit | GitHub Spec Kit (`specify`) | `uv tool install` | `specify-cli` (Python >= 3.11) |

Integrações com agentes: [integrations/spec-kit/README.md](../integrations/spec-kit/README.md).

## Node, Python e utilitários

| id | Ferramenta | Método | Pacote |
|---|---|---|---|
| typescript | TypeScript | npm | `typescript` |
| ts-node | ts-node | npm | `ts-node` (sem release recente; prefira strip-types nativo do Node >= 22.6) |
| types-node | @types/node | npm | `@types/node` |
| px-proxy | Px | pipx | `px-proxy` (comando `px`) |
| rtk | RTK | instalador oficial | `rtk-ai/rtk` `install.sh` (confere SHA-256 da release) |
| context-mode | context-mode | npm | `context-mode` (Elastic License 2.0; Node >= 22.5) |
| github-cli | GitHub CLI | pacman | `extra/github-cli` |
| ai-memory | ai-memory | AUR | `ai-memory-bin` (MIT; mantido pelo autor) |

## Integrações (alteram configuração, sempre com confirmação humana)

| id | O que faz | Como |
|---|---|---|
| rtk-claude-init | hook global do RTK no Claude Code | `rtk init --global`, depois de checar as flags em `--help` |
| context-mode-claude | plugin do context-mode | `claude plugin marketplace add mksglu/context-mode` + `install context-mode@context-mode` |
| caveman | plugin Caveman | `claude plugin marketplace add JuliusBrussee/caveman` + `install caveman@caveman` |
| egm-agy | plugin Elephant-Goldfish Model no Antigravity CLI | `agy plugin install https://github.com/google/elephant-goldfish-model` |
| egm-claude | plugin Elephant-Goldfish Model no Claude Code | `claude plugin marketplace add google/elephant-goldfish-model` + `install egm@egm` |
| egm-codex | plugin Elephant-Goldfish Model no Codex | `codex plugin marketplace add google/elephant-goldfish-model` + `add egm@egm` |
| obsidian-claude / obsidian-codex / obsidian-agy | conector oficial do Obsidian (skills de Markdown, Bases, Canvas, Obsidian CLI, Headless, Defuddle, Knap) | `claude plugin marketplace add obsidianmd/obsidian-skills` + `install obsidian@obsidian-skills` / `codex plugin marketplace add obsidianmd/obsidian-skills` + `add obsidian@obsidian-skills` / `agy plugin install https://github.com/obsidianmd/obsidian-skills` |
| claude-mem | memória persistente entre sessões (thedotmack/claude-mem) | `npx claude-mem@<versão> install` (telemetria off; sem terminal usa `--provider claude`) |
| ai-memory-setup | dados, serviço de usuário e conexão dos agentes ao ai-memory | `ai-memory setup` (ele mesmo pergunta quais agentes; `--plan` no dry-run) |
| claude-skill-aiws | skill que ensina o Claude a usar o aiws | copia `integrations/claude/skills/aiws` para `~/.claude/skills/aiws` |
| claude-skill-writes | skill `writes` (ficção literária, fantasia e ficção científica) no Claude Code | copia `integrations/skills/writes` para `~/.claude/skills/writes` |
| codex-skill-writes | skill `writes` no Codex | copia `integrations/skills/writes` para `~/.agents/skills/writes` |
| opencode-skill-writes | skill `writes` no OpenCode | copia `integrations/skills/writes` para `~/.config/opencode/skills/writes` |
| antigravity-skill-writes | skill `writes` no Antigravity (CLI, App e IDE) | copia `integrations/skills/writes` para `~/.gemini/config/skills/writes` |
| claude-skills-blender | 16 skills de Blender via MCP (kevinbadi/blender-skills) | clone raso + cópia de cada `<skill>/` para `~/.claude/skills/<skill>` |
| shadcn-mcp-claude / shadcn-mcp-agy | MCP do shadcn/ui | `claude mcp add --scope user shadcn -- npx -y shadcn@latest mcp` / `agy mcp add shadcn -- ...` |
| magic-21st-claude / magic-21st-agy | plugin 21st (ex-Magic MCP; chave em `API_KEY_21ST`) | `claude plugin marketplace add 21st-dev/magic-mcp` + `install 21st@21st-dev` / `agy plugin install https://github.com/21st-dev/magic-mcp` |
| frontend-design-claude / frontend-design-agy | skill frontend-design da Anthropic | `claude plugin install frontend-design@claude-plugins-official` / clone esparso + `agy plugin install <dir>` |
| web-design-guidelines-claude / -agy | skill de revisão de UI da Vercel | clone esparso de `vercel-labs/agent-skills` + cópia para `~/.claude/skills` / `~/.gemini/config/skills` |
| chrome-devtools-mcp-claude / -agy | MCP + skills do Chrome DevTools | `claude plugin install chrome-devtools-mcp@chrome-devtools-plugins` / `agy mcp add chrome-devtools -- npx -y chrome-devtools-mcp@latest --no-usage-statistics` |
| frontend-skills | 9 skills de frontend/design para Claude Code, Codex, OpenCode e Antigravity | clone raso de cada upstream + cópia para `~/.claude/skills`, `~/.codex/skills`, `~/.config/opencode/skills`, `~/.gemini/config/skills` |
| devops-<skill>-claude / -codex / -opencode / -agy | 39 skills DevOps de ahmedasmar/devops-claude-skills (`1489c33`), akin-ozer/cc-devops-skills (`276af75`) e Jeffallan/claude-skills (`111c923`, devops-engineer), commits auditados; k8s-troubleshooter é um merge local com k8s-debug; proxmox-ops e proxmox-hardening são skills próprias (perfil `proxmox`). Catálogo em `config/tools.d/devops.ini` | clone raso/esparso fixado em `ref` (um cache por repositório) + cópia para `~/.claude/skills`, `~/.agents/skills`, `~/.config/opencode/skills`, `~/.gemini/config/skills`; o merge vem de `integrations/skills/devops` (sem plugin) |
| backend-<skill>-claude / -codex / -opencode / -agy | 61 skills Java/Spring Boot, seleção curada sem duplicatas: jdubois/dr-jskill (`a916637`), nathankim0/clean-architecture-skills (`e27a49d`), decebals/claude-code-java (`0490434`), affaan-m/everything-claude-code (`4adeee6`), alirezarezvani/claude-skills (`b0f2dfc`), Jeffallan/claude-skills (`111c923`), sivaprasadreddy/sivalabs-agent-skills (`e590576`), rrezartprebreza/spring-boot-skills (`b90c3db`, trilha spring-boot-4) e anthropics/skills (`6e83444`, webapp-testing) e piomin/claude-ai-spring-boot (`1e8c9f6`), commits auditados. Catálogo em `config/tools.d/backend.ini` | clone raso/esparso fixado em `ref` + cópia para os 4 diretórios de skills; dr-jskill fica na raiz do repositório e usa `skill_include` (sem plugin) |
| backend-conventions-…, backend-engineering-workflow-… | skills locais em `integrations/skills/backend`: conventions (cópia ajustada da do piomin: regras pessoais do autor viram padrão que o projeto sobrescreve, sem o group ID dele) e engineering-workflow (princípios do antigo `CLAUDE.md` do piomin) | `asset`: cópia para os diretórios de skills; no Antigravity a conventions entra no plugin via `plugin_overlay` |
| backend-agent-<agente>-claude / -codex / -opencode; backend-piomin-agy | 7 subagentes de piomin/claude-ai-spring-boot (`1e8c9f6`): architect, code-reviewer, devops-engineer, docker-expert, kubernetes-specialist, security-engineer, spring-boot-engineer | `.md` em `~/.claude/agents` e `~/.config/opencode/agents`; TOML de agent role em `~/.codex/agents`; no Antigravity, `agy plugin install` do repositório no commit fixado (10 skills + 7 agentes), com a conventions local sobreposta |
| go, gopls, golangci-lint, delve, govulncheck | toolchain Go do repositório extra | `sudo pacman -S --needed`; binário já presente (asdf, mise, go install) é detectado e não reinstalado |
| gopls-mcp-claude / gopls-mcp-agy | MCP oficial do gopls (`go_workspace`, `go_search`, `go_symbol_references`, `go_diagnostics`, `go_rename_symbol`, `go_vulncheck` etc.) | `claude mcp add --scope user gopls -- gopls mcp` / `agy mcp add gopls -- gopls mcp`; depende de `gopls` v0.20+ |
| golang-<skill>-claude / -codex / -opencode / -agy | 28 skills Go: samber/cc-skills-golang (`545e9d9`, 25), saisudhir14/claude-skills (`edef07b`: go-project-layout), cxuu/golang-skills (`91f0c2e`: go-code-review) e Jeffallan/claude-skills (`111c923`: golang-pro). Catálogo em `config/tools.d/golang.ini` | clone esparso fixado em `ref` + cópia; nas do samber e na do cxuu, `skill_strip_keys = allowed-tools`; sem `evals/` |
| golang-agent-<agente>-claude / -codex / -opencode | 6 subagentes locais em `integrations/agents/golang`: go-architect e go-code-reviewer (só leitura), go-api-builder, go-test-writer, go-benchmarker, go-docs-writer | `git_agent` com `agent_local = yes`: `.md` copiado ou TOML do Codex gerado, sem clone |
| rust, rust-analyzer, cargo-nextest, cargo-audit, cargo-deny, cargo-llvm-cov | toolchain Rust do repositório extra (pacote `rust`, sem rustup) | `sudo pacman -S --needed`; binário já presente (rustup, cargo install) é detectado e não reinstalado |
| beautiful-rust-mcp-claude | MCP remoto do Beautiful Rust (busca nas regras, explica lints do clippy, versões de crates) | `claude mcp add --scope user --transport http beautiful-rust https://mcp.beautifulrust.dev/mcp`; só Claude Code (`mcp_url`) |
| rust-<skill>-claude / -codex / -opencode / -agy | 17 skills Rust: leonardomso/rust-skills (`0e94a9e`), morganlinton/BeautifulRust (`b971843`: rust-best-practices, rust-review, rust-port), affaan-m/ecc (`4adeee6`: rust-patterns, rust-testing), wshobson/agents (`e66c24f`: rust-async-patterns), actionbook/rust-skills (`5c40d3a`: só unsafe-checker) e Impertio-Studio/Rust-Claude-Skill-Package (`f7600b3`: 7 rust-errors-*, rust-syntax-edition-2024, rust-impl-workspaces). Catálogo em `config/tools.d/rust.ini` | clone esparso fixado em `ref` + cópia de `SKILL.md` e das pastas de referência; sem `evals/`, `checks/` nem scripts |
| rust-agent-<agente>-claude / -codex / -opencode | 7 subagentes locais em `integrations/agents/rust`: rust-architect, rust-unsafe-auditor e rust-code-reviewer (só leitura), rust-implementer, rust-build-fixer, rust-test-writer, rust-perf | `git_agent` com `agent_local = yes`: `.md` copiado ou TOML do Codex gerado, sem clone |
| frontend-<skill>-claude / -codex / -opencode / -agy | web-artifacts-builder (anthropics/skills `6e83444`), playwright-skill (`dd47a6a`), shadcn (shadcn-ui/ui `c1ead5c`), d3-viz (`e198c87`), frontend-slides (`9906a34`), web-asset-generator (`c6d56dc`). Catálogo em `config/tools.d/frontend.ini` | clone raso/esparso fixado em `ref` + cópia para os 4 diretórios de skills |
| mobile-<skill>-… | 25 skills de expo/skills (`a857fb5`). Catálogo em `config/tools.d/mobile.ini` | idem |
| security-<skill>-… | 15 skills de trailofbits/skills (`149d7b2`, CC-BY-SA-4.0) e ffuf-web-fuzzing (`50fd4af`). Catálogo em `config/tools.d/security.ini` | idem |
| science-<skill>-… | 10 skills de K-Dense-AI/scientific-agent-skills (`4c84072`). Catálogo em `config/tools.d/science.ini` | idem |
| models-3d-sculta-claude / -codex / -opencode / -agy | skill sculta de wrong-nebula/sculta (`c2d1aa9`, GPL-3.0). Catálogo em `config/tools.d/models-3d.ini` | clone fixado em `ref` + cópia só de `SKILL.md` e `LICENSE` (`skill_include`) |
| models-3d-sculta-mcp-claude / -agy | MCP do Sculta (eval, inspect, tx, export), motor 3D em WASM | `claude mcp add --scope user sculta -- npx -y -p sculta-3d@0.4.6 sculta-mcp` / `agy mcp add sculta -- …` |
| models-3d-tripo-mcp-claude | MCP remoto do Tripo AI (texto/imagem para 3D, assets e canvases do Tripo Studio); serviço proprietário, login OAuth, consome créditos | `claude mcp add --scope user --transport http tripo https://msapi.tripo3d.ai/mcp`; só Claude Code (`mcp_url`) |
| spring-ai-agent-utils, get-shit-done | biblioteca Java por projeto; framework com hooks | `manual`: o aiws mostra o procedimento e não instala |
| ccgs | template Claude Code Game Studios (por projeto, não altera `~/.claude`) | espelha a release auditada (v1.3.0) em `~/.local/share/aiws/ccgs` e instala `ccgs-new <dir>` |

## Assets do repositório

| id | Destino | Função |
|---|---|---|
| px-start | `~/.local/bin/px-start` | sobe o Px em segundo plano; `eval "$(px-start)"` exporta `HTTP(S)_PROXY` |
| aws-refresh | `~/.local/bin/aws-refresh` | valida/renova a sessão SSO de um perfil; `--export` imprime credenciais temporárias |
| devin-wrapper | `~/.local/bin/devin` | encaminha para `~/.local/share/aiws/devin/current/bin/devin` |

## Fora do catálogo, de propósito

- **Pacote npm `@anthropic-ai/claude-code`**: duplicaria o instalador nativo. Está listado em `alternatives`.
- **`opencode-ai` (npm)**: duplicaria o instalador oficial.
- **Instaladores `npx`/`curl` do Caveman**: o plugin do Claude Code é o caminho documentado
  e não depende de onde o Caveman guarda a config.
- **Clone do repositório `mksglu/context-mode`**: uma única fonte (npm) evita duas instalações conflitantes.

## Pacotes do sistema por distro (`method = system`)

Verificado em **2026-12-07** em containers `archlinux`, `debian:stable` (13), `ubuntu:24.04` e `fedora:latest` (43).
"—" = sem pacote nos repositórios oficiais: o `aiws` mostra a alternativa (`install_hint`) e não instala.

| id | Arch | AUR | Debian/Ubuntu | Fedora |
|---|---|---|---|---|
| kiro-cli | — | `kiro-cli` | — | — |
| vscode-oss | `code` | — | — | — |
| vscode | `visual-studio-code-bin` | `visual-studio-code-bin` | — | — |
| vscodium | `vscodium-bin` | `vscodium-bin` | — | — |
| cursor-ide | `cursor-bin` | `cursor-bin` | — | — |
| antigravity-ide | `antigravity-ide` | `antigravity-ide` | — | — |
| zed | `zed` | — | — | — |
| kiro-ide | — | `kiro-ide` | — | — |
| ai-memory | — | `ai-memory-bin` | — | — |
| github-cli | `github-cli` | — | `gh` | `gh` |
| go | `go` | — | `golang-go` | `golang` |
| gopls | `gopls` | — | `gopls` | `gopls` |
| golangci-lint | `golangci-lint` | — | — | `golangci-lint` |
| delve | `delve` | — | `delve` | `delve` |
| govulncheck | `govulncheck` | — | `govulncheck` | `govulncheck` |
| rust | `rust` | — | `rustc cargo` | `rust cargo` |
| rust-analyzer | `rust-analyzer` | — | `rust-analyzer` | `rust-analyzer` |
| cargo-nextest | `cargo-nextest` | — | — | — |
| cargo-audit | `cargo-audit` | — | — | — |
| cargo-deny | `cargo-deny` | — | — | `cargo-deny` |
| cargo-llvm-cov | `cargo-llvm-cov` | — | — | — |

No Ubuntu 24.04 não há `rust-analyzer`; o Debian 13 tem.
