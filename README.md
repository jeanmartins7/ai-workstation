# AI Workstation (`aiws`)

[![CI](https://github.com/jeanmartins7/ai-workstation/actions/workflows/ci.yml/badge.svg)](https://github.com/jeanmartins7/ai-workstation/actions/workflows/ci.yml)

Bootstrap idempotente e auditável que transforma uma instalação Linux existente (Arch, Debian/Ubuntu ou Fedora)
em uma estação de desenvolvimento assistido por IA: agentes de programação (Claude Code,
Codex, Gemini, OpenCode, Copilot, Cursor, Antigravity, Kimi, Devin, Kiro), IDEs, Spec Kit,
Elephant-Goldfish Model (EGM), ferramentas Node/Python, RTK, context-mode, Caveman e scripts auxiliares.

Tudo sai de um **catálogo declarativo** (`config/tools.ini`). O núcleo (`bin/aiws` + `lib/`)
não conhece nenhuma ferramenta específica.

## Início rápido

Pela release (tarball conferido por SHA-256, instalado em `~/.local/share/aiws`, sem root):

```bash
curl -fsSLO https://github.com/jeanmartins7/ai-workstation/releases/latest/download/install.sh
less install.sh && bash install.sh
```

Ou pelo repositório:

```bash
git clone https://github.com/jeanmartins7/ai-workstation.git
cd ai-workstation
./bootstrap.sh                          # link ~/.local/bin/aiws + verificação de pré-requisitos
```

Depois:

```bash
aiws list                               # o que existe e o que já está instalado
aiws install --profile core --dry-run   # plano, sem alterar nada
aiws install --profile core             # instala, confirmando cada etapa sensível
aiws doctor
```

## Distribuições

| Família | Detectada por (`/etc/os-release`) | Pacotes do sistema |
|---|---|---|
| `arch` | Arch, Omarchy, CachyOS, EndeavourOS, Manjaro e derivadas (`ID_LIKE=arch`) | `pacman` (+ AUR com revisão do PKGBUILD) |
| `debian` | Debian, Ubuntu, Mint, Pop!_OS e derivadas | `apt-get` |
| `fedora` | Fedora, RHEL, Rocky, Alma e derivadas | `dnf` |

Em outras distros, só as entradas `method = system` ficam indisponíveis; npm, pipx, uv,
skills, agentes e plugins funcionam igual. Para forçar uma família: `AIWS_DISTRO=debian aiws …`.
Entradas sem pacote para a sua distro aparecem como `manual`, com a alternativa oficial
(`install_hint`); o aiws nunca adiciona repositórios de terceiros.

## Pré-requisitos (verificados, nunca instalados)

| Item | Regra |
|---|---|
| `git` | presente |
| `aws` | presente (o aiws não instala nem configura a AWS CLI) |
| `node` | >= 22, comparação semântica. Gerenciado por você (NVM). O aiws nunca roda `nvm use/alias` |
| `npm` | do Node ativo. O prefixo global precisa ser gravável. `sudo npm` nunca é usado |
| `python`, `pip` | `python -m pip` do mesmo interpretador |
| `pipx` | presente, com `PIPX_BIN_DIR` no `PATH` |
| `uv` | opcional (exigido pelo Spec Kit) |

Se um item falta, só as ferramentas que dependem dele são puladas. Com `--strict`, a execução para.

## Comandos

| Comando | Descrição |
|---|---|
| `aiws preflight` | relatório de pré-requisitos |
| `aiws list [--remote]` | ferramentas, estado, versão instalada/disponível |
| `aiws list profile` | perfis do catálogo: `instalado`, `parcial` ou `disponível` (x/y ferramentas) |
| `aiws install <id...>` / `--only a,b` / `--category c` / `--profile p` / `--all` | instala |
| `aiws update [id...]` | atualiza o que é gerenciado (pacotes do sistema: só orienta a atualização da distro) |
| `aiws verify [id...]` | roda o comando de verificação de cada ferramenta |
| `aiws doctor` | PATH, prefixo npm, binários duplicados, atualizações pendentes, catálogo |
| `aiws status` | resumo |
| `aiws report [arquivo.md]` | relatório Markdown completo, com descoberta |
| `aiws discover` | sugestões de ferramentas novas, descontinuadas e duplicadas (somente leitura) |
| `aiws backup-config` | backup das configs que integrações podem alterar (nunca credenciais) |
| `aiws validate` | valida o catálogo e os drop-ins |

Opções: `--dry-run`, `--yes`, `--non-interactive`, `--no-menu`, `--strict`, `--exclude a,b`,
`--log-file arq`, `-v`.

### Caixas de seleção no `install`

`aiws install --profile …` (ou `--category`, `--all`, `--only`) com mais de uma
ferramenta abre caixas de marcação em vez de perguntar s/N item a item:

1. **Ferramentas**: uma linha por ferramenta; as variantes de cada agente
   (ex.: `dr-jskill` para Claude, Codex, OpenCode e Antigravity) viram uma linha só.
   A primeira linha, **Selecionar tudo**, marca/desmarca todas.
2. **Provedores**: para quais agentes (Claude Code, Codex, OpenCode, Antigravity)
   instalar as skills, agentes e plugins marcados. A primeira linha marca/desmarca todos.

Teclas: `↑/↓` (ou `k/j`) movem, `Espaço` marca, `a` marca/desmarca tudo, `PgUp/PgDn`
rolam, `Enter` confirma, `q`/`Esc` cancela. Tudo começa marcado.

Depois do plano e de uma confirmação única, o que foi marcado é aplicado sem novas
perguntas: as caixas valem como a confirmação humana das integrações que alteram
config. Continuam perguntando: revisão de PKGBUILD do AUR e substituição de arquivo
existente que difere do repositório. As caixas não abrem com ids digitados
(`aiws install a b`), `--yes`, `--non-interactive`, `--no-menu` ou sem terminal.

### O que `--yes` e `--all` **não** fazem

- Não aceitam pacotes AUR (sempre exigem revisão do PKGBUILD por uma pessoa).
- Não aplicam integrações que alteram `~/.claude`, `~/.codex` etc. (`modifies_config = yes`).
- Não sobrescrevem arquivos existentes que diferem do repositório.
- Não fazem login, não aceitam licenças e não removem nada.
- `--all` ignora ferramentas `manual` (sem método verificável) e obsoletas.

## Perfis

Perfis agrupam ferramentas por domínio. Combine vários com vírgula
(`aiws install --profile ia,backend`) e veja o estado com `aiws list profile`.

| Perfil | Conteúdo |
|---|---|
| `core` | base mínima: claude-code, codex, spec-kit, rtk, context-mode, github-cli, rtk-claude-init, egm-agy, egm-claude, egm-codex, skill aiws, skill skill-guard (triagem de skills nos 4 agentes), skill git-worktree (worktrees isoladas nos 4 agentes) |
| `ia` | todos os agentes CLI (Claude Code, Codex, Gemini, Copilot, OpenCode, Cursor, Antigravity, Kimi, Devin, Kiro) e extensões de agente: rtk, context-mode, caveman, claude-mem, ai-memory, EGM, Obsidian |
| `ide` | Code-OSS, Cursor, Antigravity IDE, Zed, Kiro IDE |
| `backend` | typescript, ts-node, @types/node; 63 skills Java/Spring Boot (dr-jskill, Clean Architecture, java-architect, code review Java, git-commit, Spring Boot 4: JPA, segurança, OAuth2/JWT, mensageria, CQRS, observabilidade, Spring AI, testes; conventions ajustada e engineering-workflow locais) e 7 subagentes do piomin (architect, code-reviewer, spring-boot-engineer etc.) no Claude Code, Codex, OpenCode e Antigravity |
| `golang` | backend Go: go, gopls, golangci-lint, delve e govulncheck (pacotes da distro); MCP do gopls no Claude Code e no Antigravity CLI; 28 skills Go (samber/cc-skills-golang sem `allowed-tools`, golang-pro, go-code-review do cxuu, go-project-layout) nos 4 agentes; 6 subagentes locais (go-architect, go-api-builder, go-test-writer, go-benchmarker, go-docs-writer, go-code-reviewer) no Claude Code, Codex e OpenCode |
| `rust` | Rust: rust (rustc, cargo, clippy, rustfmt), rust-analyzer, cargo-nextest, cargo-audit, cargo-deny e cargo-llvm-cov (pacotes da distro); MCP remoto Beautiful Rust (HTTP, opcional) no Claude Code; 17 skills Rust (rust-skills, Beautiful Rust, rust-patterns/testing, rust-async-patterns, unsafe-checker, rust-errors-*) nos 4 agentes; 7 subagentes locais (rust-architect, rust-implementer, rust-build-fixer, rust-test-writer, rust-perf, rust-unsafe-auditor, rust-code-reviewer) no Claude Code, Codex e OpenCode |
| `frontend` | shadcn MCP, 21st Magic, frontend-design, web-design-guidelines e Chrome DevTools MCP no Claude Code e no Antigravity CLI; frontend-skills; skills web-artifacts-builder, playwright-skill, shadcn, d3-viz, frontend-slides e web-asset-generator nos 4 agentes |
| `mobile` | 25 skills oficiais do Expo (React Native, Expo Router, EAS) no Claude Code, Codex, OpenCode e Antigravity |
| `devops` | 39 skills DevOps (Terraform/Terragrunt, Kubernetes, Helm, custos AWS, CI/CD, Ansible, Docker, observabilidade, GitOps, Proxmox) no Claude Code, Codex, OpenCode e Antigravity; aws-refresh |
| `security` | 15 skills de AppSec da Trail of Bits (Semgrep, CodeQL, variantes, supply chain, CVSS) e ffuf-web-fuzzing nos 4 agentes |
| `proxmox` | skills proxmox-ops e proxmox-hardening nos 4 agentes (subconjunto de `devops`) |
| `writes` | skill `writes` no Claude Code, Codex, OpenCode e Antigravity |
| `science` | 10 skills de dados e escrita científica (EDA, estatística, scikit-learn, Polars, Matplotlib, seaborn, revisão de literatura) nos 4 agentes |
| `models-3d` | skill `sculta` (modelagem 3D headless: CAD, engrenagens, booleanas, export .glb/.step/.3mf/.stl) nos 4 agentes e MCP do Sculta (`sculta-3d@0.4.6`, WASM) no Claude Code e no Antigravity CLI, e MCP remoto do Tripo AI (texto/imagem para 3D, OAuth) no Claude Code |
| `gamedev` | CCGS (estúdio de jogos) e skills de Blender/3D |
| `proxy` | px-proxy e px-start (proxy corporativo NTLM/Kerberos) |
| `full` | instalação automática de tudo que é elegível, igual a `--all` (exclui `manual` e obsoletas) |

`full` é virtual: não aparece na chave `profiles` das entradas. Ferramentas sem
perfil (vscode, vscodium) entram só por id ou por `full`. O antigo `agents`
ainda é aceito e vira `ia` com aviso.

## Estrutura

```
bin/aiws                 CLI principal
bootstrap.sh             link do comando + preflight
lib/                     common, detection, catalog, downloads (checksums/backups), adapters, reporting, discovery
config/tools.ini         catálogo (fonte única da verdade)
config/tools.d/          extensões do catálogo sem tocar no núcleo
config/defaults.conf     padrões (sobrescritos por ~/.config/aiws/aiws.conf)
config/discovery.ini     consultas da descoberta
installers/              instaladores custom (Devin via tarball+SHA-256, integração RTK)
integrations/            skill do Claude Code, skills comuns a vários agentes (skills/, skills/devops/, skills/git/), guia do Spec Kit
assets/                  px-start.sh, aws-refresh.sh, devin-wrapper.sh
tests/                   unitários + integração (HOME descartável e stubs)
docs/                    arquitetura, segurança, ferramentas suportadas, troubleshooting
```

A estrutura sugerida no enunciado (`scripts/install.sh`, `scripts/update.sh` …) virou
subcomandos de um único `bin/aiws`, e `installers/<categoria>/` só existe onde há lógica
própria. Ferramentas comuns são instaladas pelos adaptadores genéricos, guiadas pelo catálogo.

## Estado e logs

- `~/.local/state/aiws/installs.tsv`: histórico de instalações (data, id, método, pacote, versão, origem)
- `~/.local/state/aiws/logs/`: logs de install/update (modo 600, com redação de segredos)
- `~/.local/state/aiws/backups/<timestamp>/`: backups antes de qualquer sobrescrita
- `~/.cache/aiws/scripts/`: cópia de cada script de fornecedor executado, para auditoria

## Testes

```bash
make test        # bash -n + validação do catálogo + 31 testes (sem rede, sem sudo)
make lint        # shellcheck, se instalado
```

## Relação com os scripts antigos

`../install_dev_apps.sh` continua existindo e não foi alterado. As partes de IA dele
(Antigravity, OpenCode, RTK, Zed, Spec Kit, Kiro) foram migradas para o catálogo, com estas correções:

- `pacman -Syu --noconfirm` e `--noconfirm` no AUR foram removidos (o aiws nunca atualiza o sistema sozinho);
- o Spec Kit passou de `pip install git+...` em `~/venv` para `uv tool install specify-cli` (método oficial atual);
- o Antigravity CLI é detectado por `agy` (o comando `antigravity` é a IDE);
- `rtk init` só roda depois de conferir as flags em `rtk init --help`, e com backup.

## Licença

MIT. Veja [LICENSE](LICENSE). As ferramentas instaladas têm licenças próprias
(várias são proprietárias). Veja [docs/supported-tools.md](docs/supported-tools.md).
