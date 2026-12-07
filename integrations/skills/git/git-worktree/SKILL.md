---
name: git-worktree
description: Criar, usar e limpar git worktrees para trabalho isolado e paralelo — uma worktree por tarefa, sessão ou subagente. Detecta isolamento existente, prefere a ferramenta nativa do agente (EnterWorktree, claude --worktree, subagente com isolation worktree) e cai para scripts/worktree.sh nos demais agentes. Cobre .worktreeinclude (.env e configs locais), dependências e testes de base, limpeza segura sem perder trabalho e hooks WorktreeCreate/WorktreeRemove do Claude Code. Use ao começar uma feature isolada, rodar agentes em paralelo, revisar um PR sem mexer na branch atual, executar um plano de implementação, ou quando o usuário falar em worktree, "trabalhar em paralelo", "isolar" ou "outra branch sem stash".
---

# git-worktree — workspaces isolados para trabalho paralelo

Uma worktree é uma segunda checkout do mesmo repositório, em outra pasta e em
outra branch, compartilhando o mesmo `.git`. Cada tarefa ou agente trabalha na
sua pasta, sem `stash` e sem pisar nos arquivos dos outros.

`scripts/worktree.sh` (nesta skill) faz o caminho manual: criar, listar,
remover e servir de hook do Claude Code. Rode-o de dentro do repositório:
`bash <dir-da-skill>/scripts/worktree.sh <comando>`.

## Regras

- **Detecte antes de criar.** Já estar numa worktree isolada é comum (sessão
  aberta com `--worktree`, subagente isolado). Não crie worktree dentro de
  worktree.
- **Não brigue com o harness.** Se o agente tem ferramenta nativa de worktree,
  use-a. `git worktree add` por fora cria estado que o harness não enxerga nem
  limpa.
- **Peça consentimento** antes de criar, salvo se o usuário ou as instruções do
  projeto já pediram isolamento.
- **Nunca descarte trabalho em silêncio.** Remover worktree com alterações,
  arquivos não rastreados ou commits sem push exige confirmação explícita do
  usuário. Arquivos ignorados (`.env`, builds) somem junto com a pasta.
- **O diretório de worktrees precisa ser ignorado pelo git.** Senão a árvore
  inteira aparece como não rastreada e pode ser commitada.
- **Uma branch, uma worktree.** O git não deixa a mesma branch em duas
  worktrees. Não use `--force` para contornar isso.
- Segredos copiados por `.worktreeinclude` continuam locais: nunca os commite
  nem os mostre na conversa.

## Passo 0 — já estou isolado?

```bash
bash scripts/worktree.sh status
```

| `mode=` | Significado | Ação |
|---|---|---|
| `linked-worktree` | já é uma worktree | pule para o Passo 2; não crie outra |
| `submodule` | submódulo, não worktree | trate como checkout normal |
| `main-checkout` | checkout principal | Passo 1, com consentimento |

Equivalente manual: `git rev-parse --git-dir` difere de
`git rev-parse --git-common-dir` numa worktree (exceto em submódulo, onde
`git rev-parse --show-superproject-working-tree` imprime um caminho).
HEAD destacado numa worktree criada pelo harness: crie a branch só ao finalizar.

## Passo 1 — criar o workspace

### 1a. Ferramenta nativa (preferida)

| Agente | Como |
|---|---|
| Claude Code, sessão atual | ferramenta `EnterWorktree` (sair: `ExitWorktree`) |
| Claude Code, terminal | `claude --worktree <nome>` ou `claude -w <nome>` |
| Claude Code, subagentes | `isolation: "worktree"` na chamada do Agent, ou `isolation: worktree` no frontmatter de `.claude/agents/*.md` |
| Codex, OpenCode, Antigravity, outros | sem ferramenta nativa: use 1b |

Padrões do Claude Code:

- Pasta `.claude/worktrees/<nome>/`, branch `worktree-<nome>`. Ponha
  `.claude/worktrees/` no `.gitignore`.
- Base: `worktree.baseRef` nas settings. `"fresh"` (padrão) parte da branch
  padrão do remoto (`origin/HEAD`). `"head"` parte do `HEAD` local, com commits
  não enviados. Use `"head"` quando subagentes precisam do trabalho em andamento.
  Não aceita nome de branch: para outra base, use 1b.
- `--worktree` com nome já existente reabre a worktree em vez de criar.
- Subagente isolado carrega as instruções da sessão principal, não as da
  worktree.

### 1b. Fallback: scripts/worktree.sh

```bash
bash scripts/worktree.sh create auth-refactor            # branch feat/auth-refactor, base origin/HEAD
bash scripts/worktree.sh create fix/login-500 --fetch    # branch fix/login-500, base atualizada
bash scripts/worktree.sh create pr-123 --branch pr-123 --base origin/pr-123
```

O script:

1. Escolhe o diretório pai: `$WORKTREE_DIR`, senão `.worktrees/` ou `worktrees/`
   se existirem, senão `.worktrees/`.
2. Garante que ele é ignorado. Se o `.gitignore` não cobre, grava em
   `.git/info/exclude` (local, sem commit). Para valer para o time, adicione ao
   `.gitignore` num commit separado.
3. Cria a branch a partir da base (`origin/HEAD`, `origin/main`,
   `origin/master` ou `HEAD`) ou reaproveita uma branch local existente.
4. Copia os arquivos de `.worktreeinclude`.
5. Imprime o caminho absoluto no stdout. Trabalhe a partir dele: `cd` no
   caminho, ou caminhos absolutos nas ferramentas de arquivo.

Nome de branch: siga a convenção do projeto (veja a skill `git-workflow`).
Se `git worktree add` falhar por sandbox ou permissão, avise o usuário e
trabalhe no diretório atual.

## Passo 2 — ambiente da worktree

A worktree só tem arquivos commitados. Arquivos locais ignorados (`.env`,
`appsettings.Development.json`, `*.user`, dados de demo) precisam ser copiados.
Liste-os em `.worktreeinclude` na raiz, com sintaxe de `.gitignore`:

```gitignore
.env
.env.local
!.env.example
config/secrets.json
```

O Claude Code aplica esse arquivo nas worktrees que ele cria com git (sessão,
subagente). O `worktree.sh` também. Só arquivos não rastreados são copiados.

Depois instale dependências conforme o projeto:

| Arquivo | Comando |
|---|---|
| `package-lock.json` / `pnpm-lock.yaml` / `bun.lock` | `npm ci` / `pnpm install --frozen-lockfile` / `bun install` |
| `pom.xml` / `build.gradle*` | `./mvnw -q -DskipTests package` / `./gradlew assemble` |
| `pyproject.toml` | `uv sync` (ou `poetry install`) |
| `Cargo.toml` | `cargo build` |
| `go.mod` | `go mod download` |

Paralelismo real exige recursos separados: portas diferentes (`PORT`),
`COMPOSE_PROJECT_NAME` por worktree no Docker Compose, banco ou schema próprio
quando os testes escrevem dados.

## Passo 3 — linha de base

Rode os testes antes de mudar qualquer coisa. Base vermelha torna toda falha
posterior ambígua.

- Passou: reporte `Worktree pronta em <caminho>, branch <b>, testes ok (<N>)`.
- Falhou: reporte as falhas e pergunte se segue ou investiga.

## Finalizar e limpar

1. Commit e push na worktree. PR conforme a skill `git-workflow`.
2. Confira o estado: `bash scripts/worktree.sh list` mostra arquivos sujos e
   commits sem push de cada worktree.
3. Remova:

```bash
bash scripts/worktree.sh remove auth-refactor                  # recusa se houver trabalho
bash scripts/worktree.sh remove auth-refactor --delete-branch  # apaga a branch só se mesclada (-d)
bash scripts/worktree.sh prune                                 # limpa registros de pastas apagadas à mão
```

`--force` descarta alterações e apaga a branch com `-D`. Só com confirmação
explícita do usuário, depois de mostrar o que será perdido.

No Claude Code, sair da sessão numa worktree limpa e sem nome remove a
worktree e a branch. Com trabalho, o Claude pergunta se mantém. Worktrees de
subagente com alterações ficam até a varredura periódica. Worktree travada
(`git worktree lock`) exige `git worktree unlock` antes de remover.

## Hooks do Claude Code (opcional)

Use quando o padrão nativo não serve: outra convenção de branch, outra pasta,
ou VCS que não é git. `WorktreeCreate` **substitui** a criação nativa: recebe
JSON no stdin (`name`, `cwd`) e deve imprimir só o caminho absoluto no stdout.
Com hook, o Claude não processa `.worktreeinclude`; o `worktree.sh` processa.

Copie `scripts/worktree.sh` para `.claude/hooks/worktree.sh` no projeto e
adicione em `.claude/settings.json`:

```json
{
  "hooks": {
    "WorktreeCreate": [{ "hooks": [{ "type": "command", "timeout": 60,
      "command": "bash \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/worktree.sh hook-create" }] }],
    "WorktreeRemove": [{ "hooks": [{ "type": "command", "timeout": 30,
      "command": "bash \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/worktree.sh hook-remove" }] }]
  }
}
```

`hook-create` cria `.claude/worktrees/<nome>` na branch `feat/<nome>` a partir
de `origin/HEAD`. Ajuste com `WORKTREE_BRANCH_PREFIX` e `WORKTREE_DIR`.
`hook-remove` nunca descarta alterações: worktree suja fica no disco.
Hooks rodam com as permissões do usuário: revise o script antes de ativar.

## Referência rápida

| Situação | Ação |
|---|---|
| `status` diz `linked-worktree` | não crie outra; Passo 2 |
| Claude Code disponível | `EnterWorktree`, `claude -w`, ou `isolation: worktree` |
| Outro agente | `worktree.sh create <nome>` |
| Diretório não ignorado | `worktree.sh` grava em `.git/info/exclude` |
| Falta `.env` na worktree | `.worktreeinclude` na raiz |
| Branch já usada noutra worktree | use outra branch; não force |
| Testes de base falham | reporte e pergunte |
| Remoção recusada | commit/push, ou `--force` com confirmação |
| Pasta apagada à mão | `worktree.sh prune` |

Fontes: docs do Claude Code (worktrees, hooks), skill `using-git-worktrees`
(obra/superpowers), skill `git-worktree` (EveryInc/compound-engineering-plugin)
e o artigo de Matt Brailsford sobre hooks `WorktreeCreate`.
