# Segurança

## Modelo de ameaças considerado

| Risco | Mitigação |
|---|---|
| Script de instalação adulterado em trânsito | só HTTPS, inclusive nos redirecionamentos (`--proto =https --proto-redir =https --tlsv1.2`); URLs `http://` são recusadas no catálogo e no download |
| Script de fornecedor malicioso ou alterado | cópia guardada em `~/.cache/aiws/scripts/` com SHA-256 registrado e oferta de leitura antes da execução; nunca roda com sudo |
| Tarball adulterado (Devin) | SHA-256 conferido contra o manifesto oficial, host restrito a `static.devin.ai`, rejeição de caminhos absolutos/`..`, `--no-same-owner` |
| Pacote AUR malicioso | exibe mantenedor, votos, data e status; mostra o PKGBUILD; exige confirmação humana (`--yes` não basta); sem `--noconfirm`; o build roda sem privilégios pelo helper |
| Typosquatting em npm/PyPI | nomes fixados no catálogo com escopo do fornecedor (`@openai/codex`, `@google/gemini-cli`, `@github/copilot`); a descoberta só sugere, nunca instala |
| Execução de código vinda do catálogo | o INI é lido como dados; `verify` vira argv sem shell (`;`, `|`, `$()` viram texto) |
| Atualização parcial do Arch | nunca usa `pacman -Sy`; avisa se `checkupdates` aponta pendências; atualizações de pacotes ficam com `pacman -Syu` do usuário |
| Repositórios de terceiros (Debian/Fedora) | o método `system` só usa repositórios já configurados; nunca adiciona PPA, COPR ou repo de fornecedor nem roda `apt update`/`dnf upgrade`; ferramentas sem pacote mostram a alternativa oficial (`install_hint`) |
| `/etc/os-release` adulterado | lido como dado (chave=valor), nunca com `source`; valores fora da lista de famílias viram `unsupported` |
| `sudo npm` / `sudo pip` | proibidos; o prefixo npm não gravável é erro; existe um teste que falha se o código chamar esses comandos |
| Vazamento de segredos em logs | logs com permissão 600 e redação de padrões (`token=`, `AKIA…`, `ghp_…`, `sk-…`); assets não aceitam senha por argumento |
| Sobrescrita de configuração pessoal | backup em `~/.local/state/aiws/backups/<ts>/` antes de sobrescrever; arquivos diferentes nunca são substituídos sem revisão |
| Credenciais | `backup-config` copia só a lista explícita de configs (nunca `~/.claude/.credentials.json` nem `~/.aws/credentials`); `aws-refresh --export` só imprime no stdout |
| Execução como root | recusada para install/update/backup-config |
| Execuções concorrentes | `flock` em `~/.local/state/aiws/aiws.lock` |
| Skill com prompt injection ou código malicioso | triagem estática de toda skill antes da cópia (`lib/skillscan.sh`); achado HIGH exige humano em TTY; skill `skill-guard` com checklist de revisão manual para os agentes |

## Níveis de confirmação

- `safe`: operação descrita no plano, no espaço do usuário ou em pacote oficial. `--yes` aceita.
- `review`: AUR, integrações que alteram config e sobrescrita de arquivo diferente. Exige humano em TTY.
  Em `--non-interactive`, a etapa é pulada.
- Caixas de seleção (`aiws install` com perfil/categoria/`--all`/`--only`, em TTY): marcar
  uma integração nas caixas e confirmar o plano conta como a revisão humana de
  `modifies_config` e aceita as etapas `safe` daquela execução (como `--yes`). AUR e
  sobrescrita de arquivo diferente continuam exigindo resposta por item.
  `--no-menu` volta à confirmação etapa por etapa.

## O que o aiws nunca faz

- instalar ou trocar Node/NVM, AWS CLI ou pipx;
- `nvm use`, `nvm alias`, `chsh`, mudar ambiente gráfico ou display manager;
- logins, aceitar licenças, ler ou gravar tokens;
- remover pacotes, arquivos, sessões ou projetos;
- executar algo encontrado pela descoberta.

## Triagem de skills

Nenhuma skill chega a `~/.claude/skills`, `~/.agents/skills`,
`~/.config/opencode/skills` ou `~/.gemini/config/skills` pelo aiws sem passar por
`integrations/skills/security/skill-guard/scripts/skill_scan.py` (stdlib, `python3 -I`,
não executa nada do que lê). O gate está em `lib/skillscan.sh` e é chamado por
`git_skill`, por `asset` com `kind = skill` e pelos instaladores
`frontend-skills.sh` e `blender-skills.sh`, sempre sobre a cópia exata que será
instalada e só quando ela difere do que já está no destino.

| Severidade | Exemplos | Política padrão (`AIWS_SKILL_SCAN=review`) |
|---|---|---|
| HIGH | anular instruções, esconder ações do usuário, Unicode de tag/override bidi, `curl \| sh` ou `base64 -d \| sh` em script, credencial lida e enviada à rede, `hooks:`/MCP no frontmatter, `allowed-tools` com Bash amplo, link simbólico para fora da skill, `--dangerously-skip-permissions` | mostra os achados e exige humano em TTY (`--yes` não basta; em `--non-interactive` a skill é pulada) |
| MEDIUM | os mesmos comandos em documentação, leitura de credenciais, envio para a rede, URLs de webhook/túnel, comentário HTML com ordens, zero-width, base64 longo, persistência, alteração de config de agentes | avisa e segue; `--strict` ou `AIWS_SKILL_SCAN=strict` exige humano |
| LOW | `sudo`, leitura de variáveis de ambiente, arquivo grande | só no relatório |

O relatório completo fica em `~/.local/state/aiws/skills/scan/<skill>.txt`.
`AIWS_SKILL_SCAN=off` desliga a triagem (registra aviso). A varredura é triagem,
não prova de segurança: a auditoria manual descrita nas seções abaixo continua
obrigatória para skills novas, e a skill `skill-guard` (perfil `core`, nos 4
agentes) ensina o agente a fazê-la antes de adicionar qualquer skill, inclusive
fora do aiws.

Exceções revisadas: `config/skill-scan-allow.conf` (`<skill> <regra> <arquivo>`, um
comentário por linha, sem curinga no nome da skill). Ao trocar o `ref` de uma skill
com exceção, revise de novo o diff do arquivo excetuado.

Achado conhecido sem exceção: `taste-skill` (instalada por `frontend-skills.sh`,
sem commit fixado) declara um hook `Stop` no frontmatter que roda
`scripts/gate.mjs`. A triagem pede revisão humana a cada versão nova.

## Telemetria de terceiros

Algumas ferramentas coletam telemetria por padrão. O Caveman, por exemplo, coleta
(desative com `caveman telemetry off` ou `DO_NOT_TRACK=1`). Revise a política de cada fornecedor.
O aiws não envia dados para lugar nenhum: só consulta npm, PyPI, AUR, GitHub e os manifestos oficiais.

## Skills DevOps

Perfil `devops` (`config/tools.d/devops.ini`): 39 skills copiadas para Claude Code,
Codex, OpenCode e Antigravity. Só os diretórios das skills; nenhum plugin nem
marketplace é instalado. Cada entrada fixa em `ref` o commit auditado, então uma
mudança no upstream não chega sem nova revisão.

| Origem | Commit | Skills |
|---|---|---|
| ahmedasmar/devops-claude-skills (MIT) | `1489c33ad8829a11219e423327d6b59f8339cee4` | iac-terraform, aws-cost-optimization, ci-cd, monitoring-observability, gitops-workflows |
| akin-ozer/cc-devops-skills (Apache-2.0) | `276af751e659315aaf56d3ad13d7c26f4e72e28a` | 30 geradores e validadores (Ansible, Azure Pipelines, Bash, Dockerfile, Fluent Bit, GitHub Actions, GitLab CI, Helm, Jenkinsfile, Kubernetes YAML, LogQL, Loki, Makefile, PromQL, Terraform, Terragrunt) |
| Jeffallan/claude-skills (MIT) | `111c923e6f2dd4ce293265af55662f1c36deb823` | devops-engineer (só esta; o repositório tem outras 72 skills fora do escopo DevOps) |
| merge local (`integrations/skills/devops/k8s-troubleshooter`) | os dois acima | k8s-troubleshooter = k8s-troubleshooter (ahmedasmar) + k8s-debug (akin-ozer) |
| skills próprias (`integrations/skills/devops/proxmox-*`) | — | proxmox-ops, proxmox-hardening (perfil `proxmox` também) |

Merge: só k8s-troubleshooter e k8s-debug tinham o mesmo escopo. As outras skills do
akin-ozer são geradores e validadores de uma ferramenta só e complementam as skills
amplas do ahmedasmar (ex.: terraform-validator ao lado de iac-terraform), então
ficam separadas. devops-engineer (Jeffallan) é generalista (CI/CD, Docker, Kubernetes,
Terraform, releases, incidentes) e não equivale a nenhuma outra; também fica separada.

Resultado da auditoria: nada malicioso. devops-engineer é só markdown (SKILL.md e 9
referências), sem scripts; pede aprovação explícita antes de deploy em produção. Não há Unicode oculto, binários, comentários
HTML nem texto que mande o agente ignorar o usuário ou esconder ações. Os scripts
não enviam dados para fora nem leem credenciais locais. Os `subprocess` rodam
`kubectl` com argv em lista, sem shell.

Pontos de atenção (comportamento, não malícia):

- `github-actions-validator/scripts/install_tools.sh` baixa e executa os
  instaladores de act e actionlint da branch principal (`curl | bash`, sem versão
  fixa). Instale act e actionlint pelo pacman/AUR antes; o script então só cria links.
- `gitlab-ci-validator/scripts/install_tools.sh` roda `npm install -g gitlab-ci-local`
  sem versão fixa; o `python_wrapper.sh` cria `.venv` dentro do diretório da skill.
- Outros validadores instalam dependências Python com pip, sempre em venv
  (temporário, em `~/.cache`, ou `~/.local/checkov-venv`): ansible-validator,
  azure-pipelines-validator, bash-script-validator, helm-validator,
  k8s-yaml-validator, makefile-validator, terraform-validator.
- `github-actions-validator/scripts/validate_workflow.sh` monta comandos do act com
  `eval`; não o use com nomes de arquivo vindos de fonte não confiável.
- `k8s-troubleshooter/scripts/network_debug.sh` lê o token da service account dentro
  do pod para testar a API a partir de lá; o token não é impresso. `--insecure`
  desliga a verificação TLS e só deve ser usado com aceite explícito.
- A documentação mostra `curl | sh` de instaladores oficiais (infracost,
  golangci-lint, trivy) e `kubectl apply` de manifesto por URL. O agente só deve
  rodar isso com sua confirmação.
- Fora da cópia: `monitoring-observability.skill` (zip antigo com `.pyc` compilado,
  não auditável) e os plugins `.claude-plugin`/`.codex-plugin` dos dois repositórios.

Para atualizar, revise o diff do novo commit e troque o `ref` das entradas daquele
repositório em `config/tools.d/devops.ini`. O merge local não muda sozinho:
reaplique as mudanças upstream em `integrations/skills/devops/k8s-troubleshooter`.

### Proxmox

Avaliados como referência, nenhum é instalado pelo aiws:

- **danielrosehill/Proxmox-Mgmt-Plugin** (MIT, commit `b4c23ab`): 2 skills em
  markdown, sem código. Não malicioso. Padrões frouxos: SSH como `root`, TLS sem
  verificação (`curl -k`), segredo do token na linha de comando do `curl` e
  dentro da conversa, `qm shutdown`/`pct stop` sem confirmação. Cita uma skill
  `rudder:plugin-data-storage` que não acompanha o repositório.
- **im-xiangda-li/ProxmoxMCP-Plus** (MIT, v0.7.5, commit `fdf512a`; o antigo
  `RekklesNA/ProxmoxMCP-Plus` redireciona para ele): servidor MCP em Python. Não
  malicioso: sem telemetria nem rede fora do Proxmox configurado, `shlex.quote`
  nos comandos de contêiner, verificação de chave SSH, OAuth com PKCE, CodeQL,
  gitleaks e pip-audit no CI. Ressalvas: `high_risk_mode = audit_only` por padrão
  (delete, rollback, restore e migrate rodam sem bloqueio); `stop_vm`, `reset_vm`
  e `stop_container` fora da lista de alto risco; o approval token pouco protege
  contra um agente que lê o arquivo de config; exemplos de instalação com
  `uvx proxmox-mcp-plus` sem versão fixa.

- **Markermav/ProxmoxMCP-advance** (commit `3e1ca75`, abr/2025): **rejeitado**.
  Fork sem atribuição de `canvrno/ProxmoxMCP` (MIT) que removeu o arquivo
  `LICENSE`, então a licença fica incerta. Um commit só, sem manutenção. Não
  malicioso, mas: `setup.py` depende de `modelcontextprotocol-sdk`, nome que não
  existe no PyPI e pode ser registrado por terceiros (dependency confusion); o
  `pyproject.toml` puxa o `mcp` do HEAD do GitHub sem versão; o exemplo de config
  traz `verify_ssl: false` e nem é JSON válido (tem comentários);
  `execute_vm_command` roda qualquer comando nas VMs sem política;
  `change_vm_state` aceita `stop`/`reset` sem confirmação e oferece ações que a
  API não tem (`pause`, `hibernate`). Tudo o que ele faz (6 ferramentas) o
  ProxmoxMCP-Plus já cobre com controles melhores.

As skills próprias `proxmox-ops` e `proxmox-hardening` corrigem esses pontos:
o segredo do token é resolvido por `scripts/pve-api.sh` e enviado ao `curl` pela
entrada padrão (nunca em argv nem na saída); escrita só com `--write`; TLS e
chave SSH do host verificados por padrão; níveis de risco com confirmação;
token com `privsep` e papel mínimo; sudoers só leitura sem pagers. A
configuração endurecida do MCP fica em
`integrations/skills/devops/proxmox-hardening/references/mcp-hardened-config.md`.

## Skills backend

Perfil `backend` (`config/tools.d/backend.ini`): 60 skills Java/Spring Boot para
Claude Code, Codex, OpenCode e Antigravity, mais 7 subagentes do piomin. Só os
diretórios das skills e os arquivos dos agentes; nenhum marketplace, hook nem MCP é
instalado. A única exceção a "só arquivos" é o plugin do piomin no Antigravity (ver
abaixo). Cada entrada fixa em `ref` o commit auditado.

| Origem | Commit | Skills |
|---|---|---|
| jdubois/dr-jskill (Apache-2.0) | `a91663785f682a753cc6aa3ddf7d11b8e60472bb` | dr-jskill (skill na raiz do repositório; `skill_include` copia só SKILL.md, LICENSE, versions.json, scripts, references e assets) |
| nathankim0/clean-architecture-skills (MIT) | `e27a49df1e6c4a832206c27a66e1ec28c6dac0ba` | clean-architecture, kent-beck-style |
| decebals/claude-code-java (MIT) | `049043449da59b04dc8fa9967466b171be5e49a7` | java-code-review, clean-code, solid-principles, concurrency-review, performance-smell-detection, java-migration, architecture-review, git-commit |
| affaan-m/everything-claude-code (MIT) | `4adeee6732a12d1540f49a4d50a38ce8c97f9a53` | springboot-tdd, springboot-verification |
| alirezarezvani/claude-skills (MIT) | `b0f2dfc1c27038155a910f7bc045d68b6e583a93` | senior-architect |
| Jeffallan/claude-skills (MIT) | `111c923e6f2dd4ce293265af55662f1c36deb823` | spring-boot-engineer, java-architect (mesmo commit já auditado para devops-engineer) |
| sivaprasadreddy/sivalabs-agent-skills (MIT) | `e590576810bec72b20ed3d252eac43bfcd602551` | database-design, testing-strategy, application-security |
| rrezartprebreza/spring-boot-skills (MIT) | `b90c3dbd9699c0d0bfb81660c857ef58262168e6` | 32 skills da trilha `skills/spring-boot-4` (JPA, transações, Flyway, segurança, OAuth2/JWT, mensageria, Redis, Batch, WebFlux, observabilidade, Spring AI, MCP etc.) |
| anthropics/skills (Apache-2.0) | `6e83444ffacecd38b93d1be8381967de84a427f6` | webapp-testing |
| piomin/claude-ai-spring-boot (Apache-2.0) | `1e8c9f601331ca0e1e3d8104510cc36bac8dbd35` | skills code-quality, conventions (cópia local ajustada, abaixo), design-patterns, event-driven, java-modern, jpa-patterns, logging-patterns, review-triage, spring-boot, testing-patterns; subagentes architect, code-reviewer, devops-engineer, docker-expert, kubernetes-specialist, security-engineer, spring-boot-engineer |

Curadoria: cada skill entra no contexto de toda sessão de cada agente, e skills com
o mesmo tema disputam o gatilho. Por isso há uma skill por tema. A trilha
Spring Boot 4 do rrezartprebreza é a base para Spring; as demais origens entram onde
não repetem. Ficaram de fora: a trilha `spring-boot-3` (mesmos nomes da 4);
spring-boot-scaffolding e progen (dr-jskill já cria projetos); spring-boot-verification
e testing-pyramid do rrezartprebreza (springboot-verification/-tdd do
everything-claude-code); jpa-patterns, spring-boot-patterns, security-audit,
test-quality, api-contract-review e maven-dependency-audit do decebals (cobertas pela
trilha Spring Boot 4); git-commit, changelog-generator e issue-triage do decebals
(genéricas); java-code-review, spring-boot, jspecify, spring-modulith-verifier e as
skills de processo do sivalabs (spec-writer, spec-impl, pair-programming,
apply-renovate-prs); java-architect do Jeffallan; senior-backend do alirezarezvani;
os demais springboot-* e java-coding-standards do everything-claude-code.

Método: clones rasos em diretório isolado, sem executar nada dos repositórios.
Varredura estática de todas as origens (Unicode oculto e bidi, comentários HTML,
frases de prompt injection, `curl | sh`, leitura de credenciais, `eval`/base64,
rede, persistência via hooks/cron/rc, binários) e leitura dos scripts e das
instruções de ação (push, deploy, instalação global, DROP) das skills escolhidas.

Resultado: nada malicioso nas 60 skills nem nos 7 subagentes. Não há Unicode oculto, binários,
comentários HTML com instrução (só marcadores de XML do Maven e de versão), nem
texto que mande o agente ignorar o usuário ou esconder ações. Só 4 trazem scripts
executáveis (dr-jskill, senior-architect, java-supply-chain-security, webapp-testing).

Pontos de atenção (comportamento, não malícia):

- `dr-jskill/scripts` (Node) baixam o projeto de start.spring.io e consultam o Maven
  Central; `execFileSync` com argv em lista, sem shell. As referências mostram
  `curl | sudo bash` do instalador da Azure CLI e `gh repo create --push`; o
  roteiro pergunta antes (repositório, visibilidade) e pede confirmação antes de
  force push. O agente só deve rodar isso com sua confirmação.
- `webapp-testing/scripts/with_server.py` executa o comando de `--server` com
  `shell=True`. Passe só comandos seus. Requer Playwright para Python.
- `senior-architect/scripts` e `java-supply-chain-security/scripts/sbom_inventory.py`
  usam só a biblioteca padrão do Python, leem o projeto local e não acessam a rede.
- `mcp-server/templates/mcp.json` traz uma chave de exemplo (`sk-ant-...`). Use
  variável de ambiente; nunca grave a chave real nesse arquivo.
- spring-boot-engineer é Spring Boot 3.x; a trilha rrezartprebreza é 4.x. Em projetos
  3.x, prefira as recomendações de spring-boot-engineer e spring-boot-migration.

### piomin/claude-ai-spring-boot

Só markdown: 10 skills e 7 subagentes. O único script (`.github/scripts/validate.sh`)
é do CI e não é copiado para Claude, Codex nem OpenCode. A varredura não achou Unicode
oculto, binários, frases de prompt injection nem leitura de credenciais; os
comentários HTML são de XML do Maven e o marcador `<!-- architect:plan -->`.

- design-patterns, logging-patterns e jpa-patterns substituem as do decebals (mesmo
  nome de diretório; a logging-patterns do piomin deriva da do decebals). Os agentes
  e as skills do piomin citam essas skills pelo nome, então o conjunto do piomin
  precisa estar completo.
- Sobreposição restante, aceita por pedido explícito: code-quality/review-triage
  com java-code-review, testing-patterns com springboot-tdd, spring-boot com a
  trilha spring-boot-4 do rrezartprebreza, e o subagente spring-boot-engineer com a
  skill de mesmo nome (namespaces diferentes: skill e agente não colidem).
- **architect escreve no GitHub**: lê a issue indicada e cria issues filhas,
  comentários e labels com `gh` no repositório dela. Mitigações do próprio texto:
  trata corpo e comentários da issue como dados (não como instruções), só atua
  no repositório da issue, no máximo 8 filhas, idempotente (marcador
  `architect:plan`), para se o `gh` falhar e passa o corpo por stdin (nunca
  interpola texto da issue no shell). Rode só em repositórios seus.
- architect e code-reviewer negam Write/Edit. No Codex viram
  `sandbox_mode = "read-only"`; os `gh` do architect então pedem aprovação.
- devops-engineer, docker-expert, kubernetes-specialist, security-engineer e
  spring-boot-engineer herdam todas as ferramentas do agente principal. Os exemplos
  trazem `sudo apt-get` em Dockerfile e comandos `skaffold run`/`kubectl`; o
  kubernetes-specialist manda conferir o contexto do cluster antes de deploy.

Formato por agente: Claude Code e OpenCode usam o `.md` original (`~/.claude/agents`,
`~/.config/opencode/agents`); o frontmatter já traz `mode: subagent` e
`permission.edit: deny` para o OpenCode. No Codex, o aiws converte cada agente para o
TOML de agent role (`~/.codex/agents/<nome>.toml`: name, description,
developer_instructions). O Antigravity só carrega subagentes de plugins, então lá o
repositório inteiro entra com `agy plugin install` no commit fixado: o plugin
convertido tem as 10 skills e os 7 agentes, sem hooks, MCP nem regras (conferido com
`agy plugin validate`). Por isso as skills do piomin não são copiadas também para
`~/.gemini/config/skills`.

Para atualizar, revise o diff do novo commit e troque o `ref` das entradas daquele
repositório em `config/tools.d/backend.ini`.

### Ajustes a partir do artigo "Skills-Based Development for Java & Spring Boot"

O artigo descreve o repositório do piomin em abril de 2026: 8 agentes, um `CLAUDE.md`
e as skills `java-architect` e `git-commit`. No commit `0d23826` o `CLAUDE.md` saiu e
as regras de projeto viraram a skill `conventions`.

- **conventions** (`integrations/skills/backend/conventions`, método `asset`): a
  original impõe a todo projeto Java/Maven as escolhas pessoais do autor, inclusive o
  group ID `pl.piomin.services`. A cópia local mantém as regras técnicas e passa
  Lombok, Maven, group ID, CI, versionamento e README para "Project Defaults", que
  valem só quando o projeto não decidiu. O `CLAUDE.md`/`AGENTS.md` do projeto
  prevalece, e o group ID de projeto novo é perguntado. O nome foi mantido porque os
  subagentes carregam a skill por ele. No Antigravity, o `plugin_overlay` troca a
  `conventions` do plugin pela cópia local antes do `agy plugin install`, numa cópia de
  preparo (`~/.cache/aiws/stage/backend-piomin-agy`); o clone fixado não é alterado.
  Alterações em `NOTICE.md`.
- **engineering-workflow** (local, 4 agentes): os princípios do antigo `CLAUDE.md`
  (`d87e7a3`): plano antes do código, verificação antes de concluir, elegância
  equilibrada e lições a partir de correções. Vira skill, e não texto no
  `CLAUDE.md`/`AGENTS.md` global, para não alterar a configuração global de nenhum
  agente. Só cria `tasks/lessons.md` com a concordância do usuário.
- **java-architect** (Jeffallan `111c923`, só markdown): o fluxo exige
  `./mvnw verify` e cobertura JaCoCo de 85% antes de concluir. É um portão de
  qualidade embutido: ajuste ao padrão do projeto. Sobrepõe senior-architect e
  spring-boot-engineer; entrou por pedido explícito.
- **git-commit** (decebals `0490434`, só markdown): lê `git diff --staged` e executa
  `git commit -m`; não faz push (só sugere). Concorre com o caveman-commit.
- O 8º agente citado no artigo (`java-architect` como agente) não existe mais no
  repositório; a skill de mesmo nome cobre o papel.

## Skills Go

Perfil `golang` (`config/tools.d/golang.ini`): toolchain Go do repositório extra,
MCP do gopls, 28 skills nos 4 agentes e 6 subagentes locais. Cada skill fixa em
`ref` o commit auditado.

| Origem | Commit | Skills |
|---|---|---|
| samber/cc-skills-golang (MIT) | `545e9d9aaf00df6a5ac8ff6c7bb3f977a6621bbf` | 25: code-style, naming, structs-interfaces, design-patterns, data-structures, error-handling, safety, concurrency, context, database, grpc, observability, security, testing, benchmark, performance, troubleshooting, lint, modernize, refactoring, gopls, dependency-injection, dependency-management, continuous-integration, documentation (todas `golang-*`) |
| saisudhir14/claude-skills (MIT) | `edef07bc111f56dcb70ed705e8f61bb2e65f8903` | go-project-layout |
| cxuu/golang-skills (Apache-2.0) | `91f0c2eef559a3168f9d3c38f5f99936d472b508` | go-code-review (claudemarketplace.net; inclui `scripts/pre-review.sh`, `references/WEB-SERVER.md` e `assets/review-template.md`) |
| Jeffallan/claude-skills (MIT) | `111c923e6f2dd4ce293265af55662f1c36deb823` | golang-pro (mesmo commit já auditado no perfil backend) |

MCP: `gopls mcp`, do time Go (golang/tools, BSD-3-Clause). Servidor stdio local,
sem rede, instalado pelo pacman (`gopls` 0.24 no extra). `go_vulncheck` consulta
vuln.go.dev quando chamado.

Subagentes: nenhuma origem traz subagentes Go. Os 6 são locais
(`integrations/agents/golang`), um papel por agente, conforme o artigo "Effective Go
Development with Claude" (Davin Hills): planejar antes (go-architect), implementar
contra contrato (go-api-builder), testes (go-test-writer), benchmarks
(go-benchmarker), documentação (go-docs-writer) e segunda opinião
(go-code-reviewer). go-architect e go-code-reviewer são só leitura
(`disallowedTools: Write, Edit`, `permission.edit: deny`; no Codex,
`sandbox_mode = "read-only"`). No Antigravity não há diretório de subagentes.

Curadoria: uma skill por tema, samber como base (a mais completa e atual: Go 1.27).
Ficaram de fora:

- `golang-how-to` (samber): orquestrador "sempre ativo" que pressupõe as 49 skills.
- `golang-project-layout` (samber): o checklist dela grava no `CLAUDE.md`/`AGENTS.md`
  do projeto uma diretiva permanente para carregar `golang-how-to`, "without asking
  the user" (`golang-how-to/references/project-config.md`). Substituída por
  go-project-layout do saisudhir14.
- Skills de biblioteca específica (samber-do/hot/lo/mo/oops/ro/slog, google-wire,
  uber-dig, uber-fx, spf13-cobra/viper, stretchr-testify, graphql, swagger, cli):
  carregariam contexto em toda sessão Go sem uso garantido. golang-testing já cobre
  testify; golang-dependency-injection cobre wire/dig/fx.
- `golang-pkg-go-dev` (exige o binário `godig`, de terceiro), `golang-stay-updated`
  (lista de notícias), `golang-popular-libraries` (escolha de bibliotecas opinativa).
- As outras 7 skills do saisudhir14 (inclusive a go-code-review dele, trocada pela do
  cxuu, que tem o mesmo nome e traz script e template) e o `SKILL.md` raiz: mesmos
  temas do samber.
- As outras 17 skills do cxuu (go-naming, go-testing, go-error-handling etc.): mesmos
  temas do samber. Os links `../go-*/SKILL.md` da go-code-review apontam para elas e
  ficam sem destino; os temas estão nas `golang-*`.
- "Go Backend Expert" (mcpmarket.com): aponta para nguyenthienthanh/aura-frog, que
  removeu a skill `go-expert` (consta só do CHANGELOG, versão 1.2.2).
- "golang" de rogue-dev-studio/ai-agents-rogue (`966be08`, skillsdirectory.com):
  roteiro genérico de 51 linhas, sem conteúdo de Go, preso ao `TEAM.yaml` do kit.

Método: clones rasos em diretório isolado, sem executar nada. Varredura de Unicode
oculto e bidi, comentários HTML, frases de prompt injection, `curl | sh`, `eval`/
base64, leitura de credenciais, persistência (hooks, cron, rc, settings.json),
binários e scripts, domínios de URLs e comandos de instalação.

Resultado: nada malicioso. Não há Unicode oculto (os únicos acertos foram PNGs do
logo, fora do que é copiado), comentários HTML com instrução (só
`markdownlint-disable` e um marcador de template), texto que mande ignorar o
usuário ou esconder ações, hooks, leitura de credenciais nem exfiltração. Nenhuma
skill do samber, saisudhir14 ou Jeffallan traz scripts; o `clawhub-publish.sh` do
samber (publicação) não é copiado. O único script copiado é o
`go-code-review/scripts/pre-review.sh` do cxuu, lido por inteiro: roda `gofmt -l`,
`go vet` e `golangci-lint run` no caminho indicado e imprime o resultado (texto ou
JSON), sem rede, sem escrita e sem `eval`. As URLs são go.dev, pkg.go.dev, github.com e docs de
bibliotecas; `webhook.site` só aparece como exemplo em golang-samber-slog (fora).

Pontos de atenção (comportamento, não malícia):

- `allowed-tools` em todas as skills do samber pré-aprova `Bash(go:*)`,
  `Bash(git:*)` (inclui `git push` e `reset --hard`), `Bash(golangci-lint:*)`,
  `Edit`, `Write`, `Agent` e, em várias, `WebFetch`, `WebSearch`, `Bash(gh:*)`,
  `EnterWorktree`. No Claude Code isso dispensa a confirmação enquanto a skill está
  ativa. A go-code-review do cxuu pré-aprova `Bash(bash:*)`, que cobre qualquer
  `bash -c ...`, não só o pre-review.sh. O aiws remove a chave na cópia
  (`skill_strip_keys = allowed-tools`): o agente volta a pedir permissão. O corpo e
  o resto do frontmatter ficam iguais.
- As skills sugerem `go install ...@latest` (benchstat, govulncheck, goreleaser,
  protoc-gen-go) e `brew install`. O agente deve perguntar antes de instalar; no
  Arch prefira os pacotes do extra.
- golang-continuous-integration traz workflows de exemplo (GoReleaser,
  dependabot-auto-merge, `claude-code-review.yml`). Revise permissões e segredos
  antes de copiá-los para um repositório.
- O tópico do golang-nuts (groups.google.com/g/golang-nuts/c/5QjIt8BE3_k) divulga
  skills Go para agentes; a página não renderizou por inteiro para leitura
  automatizada, então nenhum comando de instalação foi tirado dela.

## Skills Rust

Perfil `rust` (`config/tools.d/rust.ini`): toolchain Rust do repositório extra
(pacote `rust`, sem rustup), MCP remoto do Beautiful Rust só no Claude Code, 17
skills nos 4 agentes e 7 subagentes locais. Cada skill fixa em `ref` o commit
auditado e copia só `SKILL.md` e as pastas de referência (`skill_include`).

| Origem | Commit | Skills |
|---|---|---|
| leonardomso/rust-skills (MIT) | `0e94a9e517cb2539bfd30694f5d785f610c27374` | rust-skills (raiz do repo: `SKILL.md`, `rules/`, `references/`; claudemarketplace.net, explainx.ai) |
| morganlinton/BeautifulRust (MIT) | `b9718436d77ee7bcf17cdcb6aa27628feb95d97a` | rust-best-practices (com `references/`), rust-review, rust-port (skills-hub.ai) |
| affaan-m/ecc (MIT) | `4adeee6732a12d1540f49a4d50a38ce8c97f9a53` | rust-patterns, rust-testing (getclaudeskills.com) |
| wshobson/agents (MIT) | `e66c24f24d475dff3d34cc3042038b4003ced44e` | rust-async-patterns (dev.to) |
| actionbook/rust-skills (MIT) | `5c40d3ad785193231b7d0dbfb8e1eb447e5edd94` | só unsafe-checker (mcpmarket.com "Rust Developer Intelligence") |
| Impertio-Studio/Rust-Claude-Skill-Package (MIT) | `f7600b3bba295067ce5807529a000755c1c0ef67` | rust-errors-borrow-checker, -lifetimes, -trait-bounds, -async, -build-link, -runtime, -thiserror-anyhow, rust-syntax-edition-2024, rust-impl-workspaces |

MCP: Beautiful Rust (`https://mcp.beautifulrust.dev/mcp`, MIT), adicionado com
`--transport http` (campo `mcp_url`, novo; só `claude_mcp`). Código em
`mcp/src` (830 linhas) lido no commit fixado: três ferramentas só de leitura
(busca nas regras, explicação de lint, versão de crate), sem log, única saída de
rede é `index.crates.io` com cache de 5 min. O servidor recebe só os argumentos de
cada chamada (frase de busca, nome de lint ou de crate), nunca arquivos; a Vercel
vê o IP (PRIVACY.md do repositório). O código implantado pode divergir do
repositório; por isso é `optional`. Não há MCP Rust oficial: rust-analyzer entra
como LSP (pacote do extra), não como MCP.

Subagentes: os de terceiros (rust-pro do wshobson e do claudecowork/Dlaby23,
rust-expert do buildwithclaude, rust-specialist do ChrisRoyse/claudecowork,
rust-reviewer e rust-build-resolver do ecc) são genéricos, longos (o
rust-specialist tem 1.526 linhas) ou pedem `tools: Write, Edit, Bash` sem
restrição. Os 7 são locais (`integrations/agents/rust`), no mesmo formato dos de
Go, um papel por agente: rust-architect, rust-implementer, rust-build-fixer
(fluxo do rust-build-resolver do ecc), rust-test-writer, rust-perf,
rust-unsafe-auditor e rust-code-reviewer. rust-architect, rust-unsafe-auditor e
rust-code-reviewer são só leitura (`disallowedTools: Write, Edit`,
`permission.edit: deny`; no Codex, `sandbox_mode = "read-only"`).

Curadoria: uma skill por tema. Ficaram de fora:

- **actionbook/rust-skills, plugin completo** (claudemarketplace.net,
  mcpmarket.com, CLAUDE.md citado). Não é malicioso, mas é invasivo:
  - `hooks/hooks.json` registra um hook `UserPromptSubmit` cujo matcher casa com
    quase qualquer prompt ("error", "API", "how to", "model", "why", "vs" etc.). O
    `rust-skill-eval-hook.sh` então injeta instruções "MANDATORY"/"CRITICAL" que
    forçam um formato de resposta e a carga de `rust-router` e outras skills.
  - `.mcp.json` sobe `npx -y @actionbookdev/mcp@latest`, sem versão fixa, de um
    produto de automação de navegador.
  - `setup.sh` grava `Bash(agent-browser *)` em `.claude/settings.local.json`.
  - `scripts/setup-achievements.sh` copia um hook para `~/.claude/hooks` (opt-in).
  - `rust-learner` pré-aprova `Bash` e `mcp__actionbook__*`.
  - As skills m01–m15 e domain-* dependem do rust-router.
  Só a unsafe-checker entra: é autocontida, e seu `allowed-tools` só cobre
  Read, Grep e Glob. Os `U+200B` em rust-trait-explorer,
  rust-refactor-helper e rust-code-navigator (fora) ficam antes de cercas
  ```` ``` ```` de exemplos aninhados: formatação, não instrução oculta.
- apollographql/skills `rust-best-practices`: tem o mesmo nome da do Beautiful Rust e
  `allowed-tools` com `Write`, `Edit` e `Bash(cargo:*)`. Ficou a do Beautiful Rust,
  que é mais completa (inclui as Pragmatic Rust Guidelines da Microsoft) e é a base
  da rust-review. O repo apollographql/rust-best-practices é o livro de origem, não
  uma skill.
- microsoft/rust-guidelines (`28f8306`): é o livro, não uma skill. Os U+FEFF
  encontrados são BOM no início dos arquivos. O conteúdo já está nas references da
  rust-best-practices. O post do Reddit e o artigo do Medium sobre transformar as
  guidelines em skill não abriram para leitura automatizada (bloqueio
  Cloudflare/login), então nenhum repositório foi tirado deles.
- Impertio: as outras 31 skills. Elas repetem temas já cobertos. As de toolchain e
  testing documentam `curl ... sh.rustup.rs | sh` e `curl ... get.nexte.st | tar`,
  instaladores oficiais. No Arch, prefira os pacotes do extra.
- BadBeta/Rust_programming_skill e BadBeta/rust-phase-skills (elixirforum): sem
  licença. O segundo traz `install.sh` e hooks Python.
- udapy/rust-agentic-skills (mcpmarket.com "Rust Core Specialist"): voltada ao
  Gemini CLI. Traz scripts em `skills/*/src/*.sh` e frontmatter `tools:`.
- Jackneill/spz `.claude/skills/rust-developer` (awesomeskill.ai): são skills
  internas de um projeto, e `source.txt` indica cópia de terceiros. A
  rust-engineer pede `tools: Read, Write, Bash`.
- modular/skills e KSXGitHub/perfectionist (users.rust-lang.org): o primeiro é Mojo
  e o segundo é um projeto, não skill Rust.
- louloulin/claude-agent-sdk: SDK Rust para construir agentes, uma biblioteca, não
  skill/agente/MCP para instalar.
- skillteca.com.br/skills/claude-skill-rust: a página veio vazia (226 bytes).

Método: o mesmo das skills Go, com clones rasos em diretório isolado e sem
executar nada. O script de varredura (Unicode oculto e bidi, comentários HTML,
prompt injection, rede, credenciais, frontmatter, executáveis e symlinks) rodou
nos 17 repositórios e, de novo, só nos arquivos copiados.

Resultado nos arquivos copiados: nada malicioso.

- Não há Unicode oculto, comentário HTML, frase de injeção, hook, script ou
  leitura de credenciais.
- Os acertos de "rede" são código Rust de exemplo (`fn fetch()`).
- `sudo apt/dnf/pacman` e `export OPENSSL_*` aparecem só como documentação em
  rust-errors-build-link.

Pontos de atenção (comportamento, não malícia):

- rust-skills: se `rules/` faltar, a `SKILL.md` manda buscar a regra em
  raw.githubusercontent.com (branch `master`, não fixado). Como o aiws instala
  `rules/`, isso não ocorre.
- O README do leonardomso sugere `curl -o AGENTS.md .../master/SKILL.md`, que não
  é fixado. Não é usado.
- As skills sugerem `cargo install` (cargo-nextest, cargo-audit, flamegraph). O
  agente deve perguntar antes. No Arch, prefira os pacotes do extra.
- cargo-audit e cargo-deny baixam o advisory-db do RustSec (git) ao rodar.

## Skills de outros perfis (lista awesome-claude-skills e afins)

Cada item foi auditado e colocado no perfil do seu domínio. As skills copiadas seguem
o padrão do backend: só o diretório, sem plugin, marketplace, hook nem MCP, nos 4
agentes, fixadas no commit auditado. Arquivos: `config/tools.d/frontend.ini`,
`mobile.ini`, `security.ini`, `science.ini`, `models-3d.ini`.

Método igual ao do backend: varredura estática de todo o repositório e leitura dos
scripts e das instruções de ação das skills escolhidas. Os acertos de "injection",
`eval`, `curl` e credenciais nas skills de segurança são exemplos de ataque
descritos para auditoria (Semgrep, sharp-edges, agentic-actions-auditor), não
instruções ao agente. Os `\u200b` em `ANALYSIS_FORMAT.md` (audit-context-building,
spec-to-code-compliance) escapam cercas de código dentro de exemplos.

### frontend (6 skills)

| Skill | Origem e commit | Atenção |
|---|---|---|
| web-artifacts-builder | anthropics/skills `6e83444` (Apache-2.0) | `init-artifact.sh` roda `npm install -g pnpm` se faltar pnpm e instala dependências sem versão fixa; `shadcn-components.tar.gz` tem 45 arquivos `.tsx`/`.ts` de componentes |
| playwright-skill | lackeyjb/playwright-skill `dd47a6a` (MIT) | `run.js` executa o JavaScript escrito pelo agente (inclusive `--eval`), sem sandbox; `npm run setup` instala Playwright e Chromium |
| shadcn | shadcn-ui/ui `c1ead5c`, só `skills/shadcn` (MIT) | oficial; complementa o MCP do shadcn |
| d3-viz | chrisvoncsefalvay/claude-d3js-skill `e198c87` | só markdown e JSX; **sem licença declarada** (uso pessoal); skill na raiz, copiada com `skill_include` |
| frontend-slides | zarazhangrui/frontend-slides `9906a34` (MIT) | `scripts/deploy.sh` publica o deck na Vercel (`npx --yes vercel`, URL pública); `export-pdf.sh` instala Playwright num diretório temporário |
| web-asset-generator | alonw0/web-asset-generator `c6d56dc` (MIT) | scripts Python locais (Pillow), sem rede |

### mobile (25 skills, perfil novo)

expo/skills `a857fb5` (MIT), oficial do time do Expo: todas as skills de
`plugins/expo/skills`. Fica de fora `expo-skill-eval` (ferramenta interna de avaliação
do repositório). Nada malicioso; dois scripts Node (`eas-workflows/scripts/fetch.js`
baixa uma URL com cache em `.cache/` dentro da skill; `expo-ui/scripts/list-components.js`
só lê o `node_modules` do projeto). As
skills `eas-*` usam o EAS CLI e a conta Expo (nuvem); o exemplo de `eas-hosting` grava
`OPENAI_API_KEY` como variável de ambiente do EAS, não no código.

**ios-simulator-skill** (conorluddy, `86fb9ba`): não entra. Os 76 scripts usam
`xcrun simctl`, que só existe no macOS; no Arch não funciona.

### security (16 skills, perfil novo)

**Trail of Bits** (trailofbits/skills `149d7b2`, **CC-BY-SA-4.0**: atribuição e
compartilhamento pela mesma licença se você redistribuir). 15 de 99, foco em AppSec:
audit-context-building, differential-review, fp-check, sharp-edges, variant-analysis,
semgrep, codeql, sarif-parsing, semgrep-rule-creator, supply-chain-risk-auditor,
agentic-actions-auditor, cvss-scoring, vulnerability-triage-brocards,
spec-to-code-compliance, property-based-testing. Ficam de fora: contratos
inteligentes (building-secure-contracts, entry-point-analyzer), fuzzing de C/C++/Rust
(testing-handbook-skills), Trailmark, prova formal (Lean, ProVerif), skills fora de
segurança (culture-index, let-fate-decide, goal-prompt, gh-cli, git-cleanup) e as de
loop autônomo (code-improver, regression-hunt, patching-bugs). Os plugins, hooks e
agentes do repositório não são copiados.

- `supply-chain-risk-auditor/scripts` consultam OSV, npm, PyPI, proxy.golang.org,
  deps.dev e a API do GitHub: nomes e versões das dependências saem da máquina.
- `semgrep/scripts/run-scans.sh` e os scripts do CodeQL rodam as ferramentas
  localmente; instale-as antes. O CodeQL CLI tem licença própria do GitHub.
- Os `curl | sh` do repositório (rustup, uv, Dockerfile do devcontainer) estão em
  skills que não entram.

**ffuf-web-fuzzing** (jthack/ffuf_claude_skill `50fd4af`, **sem licença declarada**):
markdown e um helper Python local que analisa o JSON de resultados, gera arquivos de
requisição e wordlists numéricas. Ferramenta ofensiva: use
só em alvos com autorização por escrito.

### science (10 skills, perfil novo)

K-Dense-AI/scientific-agent-skills `4c84072` (MIT; o antigo claude-scientific-skills).
Só as 10 de uso geral, de 177: exploratory-data-analysis, statistical-analysis,
statsmodels, scikit-learn, polars, matplotlib, seaborn, scientific-visualization,
scientific-writing, literature-review. As demais são de domínio (genômica,
química, clínica, quântica) e muitas pedem chaves de APIs pagas. Os ~1.000 acertos de
"injection" no repositório são termos científicos, não instruções.

- `scientific-writing` e `literature-review` consultam doi.org e Crossref.
- `literature-review/scripts/generate_schematic_ai.py` envia o prompt à OpenRouter com
  `OPENROUTER_API_KEY`, só quando você pede o esquema gerado por IA.

### models-3d (1 skill + MCP, perfil novo)

**sculta** (wrong-nebula/sculta `c2d1aa94b5be42c4445678d0114efd30eaaed51a`,
GPL-3.0-or-later). Auditada com a skill-guard em 2026-12-07. A skill é o `SKILL.md` da
raiz do repositório; só `SKILL.md` e `LICENSE` são copiados (`skill_include`), sem o
motor Rust, o WASM, benchmarks, notebooks e a base RAG.

- Scanner no repositório inteiro: HIGH 0, MEDIUM 14, LOW 58. Todos falsos positivos
  ou fora da parte copiada: blocos `mcpServers` são exemplos de configuração
  (`docs/agent-setup.md` manda perguntar antes de editar), os `curl | sh` do rustup
  ficam em notebooks do Colab, o `curl` de `deploy-http-server.md` aponta para
  `127.0.0.1`, o `sudo` está no CI e os `ENV-READ` leem `BLENDER_BIN`, `SCULTA_BIN` e
  afins. Na cópia instalada sobra um MEDIUM (`AGENT-CONFIG`, `SKILL.md:20`, exemplo
  de `mcpServers`), que só pede confirmação com `--strict`.
- `SKILL.md`: frontmatter só com `name` e `description`, sem `allowed-tools` nem
  hooks; sem comentários HTML, Unicode invisível ou base64; corpo restrito a
  modelagem 3D.
- Ajustes: o MCP usa a versão fixa `sculta-3d@0.4.6` (o upstream usa
  `npx -y -p sculta-3d`, sem versão), e a skill vem do commit auditado, não do
  `curl …/main/SKILL.md` de `docs/agent-setup.md`.
- Pacote npm `sculta-3d@0.4.6`: `gitHead` igual ao commit auditado; `bin/`, `lib/`,
  `SKILL.md`, `AGENTS.md` e `package.json` idênticos ao repositório; sem
  dependências nem scripts de instalação. O `wasm/sculta.wasm` publicado **difere**
  do commit (build não reproduzível), mas nenhum dos dois importa funções do host
  (seção de imports vazia, carregado com `imports {}`): só calcula, sem arquivos nem
  rede.
- MCP (`bin/sculta-mcp.mjs`): `export` grava no caminho que o agente pedir e cria
  diretórios; `load("…")` lê qualquer arquivo e o entrega ao motor; `.blend` roda
  `blender --background --factory-startup --python-expr` local com caminhos
  escapados em JSON. Sem rede. Revise caminhos de export fora do projeto.
- Sobreposição: a skill `modelagem-3d-sculta` (claude.ai) cobre o mesmo motor; com
  as duas ativas, podem disputar o gatilho.

**Tripo MCP** (`https://msapi.tripo3d.ai/mcp`, Tripo AI). Serviço proprietário e
remoto, sem código para auditar; só no Claude Code, em escopo user.

- Dados: prompts, imagens enviadas e modelos gerados ficam nos servidores da Tripo.
  Não envie imagens ou textos confidenciais.
- OAuth no primeiro uso (`/mcp`). Escopos pedidos: `asset:read`, `asset:download`,
  `asset:upload`, `asset:create`, `asset:edit`, `task:read`, `task:cancel`,
  `canvas:read`, `canvas:edit`, `canvas:run`, `canvas:delete`, `billing:read` e
  `offline_access` (refresh token guardado pelo Claude Code).
- Custo: cada geração consome créditos da conta. Revogue o acesso na conta Tripo ao
  remover o MCP.

### gamedev (template Claude Code Game Studios)

**ccgs** (Donchitos/Claude-Code-Game-Studios, tag `v1.3.0` =
`abc0de79d6ceb0b5d7aa693945849b3937afbe6a`, MIT). Auditado com a skill-guard em
2026-12-08. É um template por projeto (49 agentes, 79 skills, 18 hooks, 54 scripts):
nada é copiado para `~/.claude`. As skills chamam `$CLAUDE_PROJECT_DIR/.claude/scripts`
e `.claude/docs`, e nomes como `code-review`, `help`, `settings`, `start` e
`changelog` sombreariam comandos globais, por isso não viram `git_skill`. O instalador
fixa a tag e recusa o checkout se ela não apontar para o commit auditado.

- Scanner em `.claude/`: HIGH 1, MEDIUM 35, LOW 20. Todos falsos positivos:
  `docs/setup-requirements.md:136` (`PERM-BYPASS`) avisa contra `bypassPermissions`;
  `Bash(sudo *)` (`settings.json:116`) está na lista `deny`; os blocos `hooks` de
  `settings.json` só valem dentro do projeto e chamam scripts de `.claude/hooks`;
  comentários HTML são notas de templates; `<system>`/`System:` é "sistema de jogo",
  não marcador de papel; o `curl | bash` é o instalador oficial do Claude Code na
  documentação.
- Hooks (SessionStart, PreToolUse, PostToolUse, Notification, PreCompact, Stop,
  Subagent*): validam commits, pushes, leituras e escritas, registram agentes e
  avisam via notificação local. `settings.json` nega `rm -rf`, `git push --force`,
  `git reset --hard`, `git clean -f`, `sudo`, `chmod 777` e leitura/escrita de `.env`.
- Rede: `hooks/update-check.sh` consulta `api.github.com/repos/.../releases/latest`;
  `scripts/vendor-three.sh` baixa three.js do jsDelivr só sob pedido. Nenhum envio
  de dados do usuário.
- Credenciais: sem acesso a `~/.ssh`, tokens, rc files, cron ou systemd.
  `scripts/references-save.sh` lê o log local da sessão em `~/.claude/projects/` só
  para extrair imagens coladas (base64 decodificado para arquivo, nunca executado).
  Sem Unicode invisível nem blobs base64.
- Para atualizar: revise `git diff abc0de7..<novo>` com o mesmo checklist e troque
  `PINNED_TAG` e `PINNED_REF` em `installers/utilities/ccgs.sh`.

### Catalogados como `manual` (fora de perfis e de `--all`)

- **spring-ai-agent-utils** (spring-ai-community, `3c9d5dc`, Apache-2.0): biblioteca
  Java que dá a apps Spring AI ferramentas no estilo Claude Code (shell, arquivos,
  skills, subagentes, busca web). É dependência Maven de cada aplicação, não algo da
  máquina. Nada malicioso. Na aplicação, ShellTools e FileSystemTools deixam o modelo
  executar comandos e escrever arquivos: rode em contêiner sem privilégios e restrinja
  diretórios. `aiws install spring-ai-agent-utils` mostra as coordenadas Maven.
- **get-shit-done** (gsd-build, `bdcaab2`, MIT): o instalador npm grava comandos,
  agentes e 13 hooks (checagem de atualização no npm, statusline, monitor de contexto,
  guardas de leitura e de prompt). Nada malicioso, mas os hooks se sobrepõem aos do
  context-mode, RTK, caveman e ai-memory, e o fluxo spec-driven repete o Spec Kit.
  `aiws install get-shit-done` mostra o procedimento (versão estável 1.42.3, com
  `--uninstall`).

### Rejeitado

- **loki-mode** (asklokesh/loki-mode, `eea8680`): o SKILL.md manda iniciar o Claude com
  `--dangerously-skip-permissions`. Sistema de 37 agentes com ~1.400 scripts que
  constrói, publica e opera o produto de forma autônoma. Não é malicioso, mas desliga
  a proteção que este projeto exige. Não entra no catálogo.

### Ainda fora (resto dos repositórios grandes)

- **everything-claude-code** (`4adeee6`): 1.089 skills, hooks e plugins; só as duas
  skills de teste Spring entram (perfil backend).
- **alirezarezvani/claude-skills** (`b0f2dfc`): 501 skills; só senior-architect entra.
  Os dois `.zip` (cto-advisor, ceo-advisor) só têm markdown; os `\u202e` são de um
  pseudolocalizador e de um teste de prompt injection.
