# GitHub Spec Kit — uso com os agentes da estação

Instalação (método oficial, isolado via `uv tool`):

```bash
aiws install spec-kit          # equivale a: uv tool install specify-cli
specify check                  # confere git e agentes disponíveis
```

Requisitos: Python 3.11+, `uv`, `git` e ao menos um agente compatível.

## Inicializar um projeto

```bash
specify init meu-projeto --integration claude
cd meu-projeto
```

Para um projeto existente, rode `specify init --here --integration <chave>` dentro do diretório.
Antes, leia o guia de [projetos existentes](https://github.github.io/spec-kit/guides/existing-projects.html).

Para adicionar outro agente a um projeto já inicializado:

```bash
specify integration install codex
```

## Chaves de integração dos agentes deste catálogo

As chaves foram tiradas da [lista oficial de integrações](https://github.github.io/spec-kit/integrations/index.html)
em 2026-10-28:

| Ferramenta do catálogo | Chave `--integration` |
|---|---|
| claude-code | `claude` |
| codex | `codex` |
| gemini-cli | `gemini` |
| copilot-cli | `copilot` |
| opencode | `opencode` |
| cursor-cli | `cursor-agent` |
| antigravity-cli | `agy` |
| devin-cli | `devin` |
| kimi-code | `kimi` |
| kiro-cli | `kiro-cli` |
| zed | `zed` |
| outros | `generic` |

Nem todo agente suporta todos os workflows (comandos `/speckit.*`, extensões, presets).
Confira a página da integração antes de padronizar um time. A sintaxe de invocação
varia por agente: veja [invocation syntax](https://github.github.io/spec-kit/integrations/cli.html#command-invocation).

## Atualizar

```bash
aiws update spec-kit           # uv tool upgrade specify-cli
specify self --help            # o próprio CLI também sabe checar novas versões
```

Projetos já inicializados não são alterados pela atualização do CLI. Siga o
[guia de upgrade](https://github.github.io/spec-kit/upgrade.html) para atualizar os templates de um projeto.
