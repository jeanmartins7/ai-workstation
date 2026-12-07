# Origem e licença

Cópia ajustada da skill `conventions` de [piomin/claude-ai-spring-boot](https://github.com/piomin/claude-ai-spring-boot),
commit `1e8c9f601331ca0e1e3d8104510cc36bac8dbd35`, licença Apache-2.0 (`LICENSE`, cópia do repositório).

Alterações (versão `1.2.0-aiws.1`):

- As regras do projeto do autor saíram de "Mandatory Rules" e foram para "Project Defaults", que valem só
  quando o projeto não decidiu outra coisa: sem Lombok, Maven, group ID, nome do artefato, versionamento,
  Docker Compose, CI e README.
- O group ID `pl.piomin.services` foi removido: vale o do projeto; num projeto novo, o agente pergunta e
  registra no `CLAUDE.md` / `AGENTS.md`.
- Novo parágrafo "The project's own rules win": `CLAUDE.md` / `AGENTS.md`, o build e o código existente
  prevalecem, e a revisão não aponta escolhas deliberadas do projeto.
- CI só é gerada para projeto sem CI quando o usuário concorda.
- Versões: projeto novo usa o Spring Boot 4.x mais recente; projeto existente mantém as suas. As regras
  específicas do Boot 4 (Jackson 3, starters, `RestTestClient`) não se aplicam a projetos Boot 3.

O restante do texto não foi alterado. O nome `conventions` foi mantido porque os subagentes do piomin
(`architect`, `code-reviewer`, `spring-boot-engineer`) carregam a skill por esse nome.
