# Contribuindo

## Rodar o que o CI roda

```bash
make ci        # bash -n, shellcheck (local ou via Docker), validação do catálogo e testes
```

Os testes não usam rede nem `sudo`. Eles rodam com `HOME` descartável e stubs em
`tests/fixtures/bin` (pacman, apt, dnf, npm etc.). Para simular outra distro, use
`AIWS_DISTRO=debian` (ou `arch`, `fedora`, `unsupported`).

No GitHub Actions, a suíte roda em containers `archlinux`, `debian:stable`,
`ubuntu:24.04` e `fedora:latest`, como usuário comum (o aiws recusa root).

## Commits

- Use [Conventional Commits](https://www.conventionalcommits.org/) (`feat:`, `fix:`, `docs:`, `ci:` …).
- Faça um assunto por commit, com `make ci` verde em cada um.
- Não coloque dados pessoais (e-mail, host, caminho de `$HOME`) em código, catálogo ou testes.
  Configure `git config user.email` com o e-mail `noreply` do GitHub.

## Novas ferramentas

Veja `config/tools.d/README.md`. Pacotes do sistema usam `method = system` com
`pkg_arch`, `pkg_aur`, `pkg_debian` e `pkg_fedora`. Confira cada nome no
repositório oficial da distro antes de adicionar.

## Release

1. Atualize `AIWS_VERSION` em `bin/aiws` e em `lib/core.sh`.
2. Crie e envie a tag: `git tag -s vX.Y.Z && git push origin vX.Y.Z`.
3. O workflow `Release` roda o CI, confere a versão, gera `aiws-X.Y.Z.tar.gz`,
   `install.sh` e `SHA256SUMS`, atesta a proveniência e publica a release.
