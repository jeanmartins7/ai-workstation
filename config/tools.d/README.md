# Extensões do catálogo

Coloque aqui (ou em `~/.config/aiws/tools.d/`) arquivos `*.ini` com novas
ferramentas. Eles são carregados depois de `config/tools.ini`, e um id repetido
substitui a definição anterior. Não é preciso alterar o núcleo do instalador.

Exemplo (`config/tools.d/minha-ferramenta.ini`):

```ini
[minha-ferramenta]
name = Minha Ferramenta
description = O que ela faz
category = ai_agents
kind = cli
method = npm
package = @fornecedor/minha-ferramenta
source = https://github.com/fornecedor/minha-ferramenta
bin = minha
verify = minha --version
requires = node>=22, npm
arch_support = portable
priority = optional
profiles = ia
recovery = Como recuperar uma instalação quebrada
```

Antes de adicionar:

1. Confirme que o pacote/URL pertence ao fornecedor (escopo npm, publisher do PyPI, URL do repositório).
2. Para AUR, leia o PKGBUILD e confira o mantenedor.
3. Pacotes do sistema usam `method = system` com o nome em cada família:

   ```ini
   method = system
   pkg_arch = go
   pkg_debian = golang-go
   pkg_fedora = golang
   install_hint = alternativa oficial para distros sem pacote
   ```
3. Rode `aiws validate` e `aiws install minha-ferramenta --dry-run`.

O campo `verify` é dividido em argumentos sem passar por um shell (pipes,
redirecionamentos e `$VAR` não funcionam). Os campos estão descritos em
`docs/architecture.md`.
